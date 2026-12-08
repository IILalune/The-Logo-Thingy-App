import Foundation
import IOKit

// The lid logo has its own PWM device, separate from the screen and keyboard.
final class LogoPWM {
    struct Sample: Equatable {
        let high: UInt64
        let low: UInt64
        let clock: UInt64
        let enabled: Bool

        var period: UInt64 { high + low }
        var storedLevel: Double { min(1, Double(high) / Double(period - 1)) }
        var level: Double { enabled ? storedLevel : 0 }

        func settingLevel(_ level: Double, keepEnabledAtZero: Bool = false) -> Sample {
            let level = max(0, min(1, level))
            let enabled = keepEnabledAtZero || level > 0
            // The driver rejects a full-period duty or a zero duty.
            let ticks = enabled ? max(1, UInt64((level * Double(period - 1)).rounded())) : high
            return Sample(high: ticks, low: period - ticks, clock: clock, enabled: enabled)
        }

        func matches(_ target: Sample) -> Bool {
            clock == target.clock && period == target.period
                && enabled == target.enabled && abs(Int(high) - Int(target.high)) <= 1
        }

        func properties() -> [String: Any] {
            var request: [String: Any] = [:]
            if enabled {
                let ticks = min(max(1, high), period - 1)
                let duty = UInt64((Double(ticks) * 4_294_967_296 / Double(period)).rounded())
                request["set-duty-cycle"] = NSNumber(value: duty)
            }
            // A write without this property disables the controller on this model.
            request["set-enabled"] = enabled
            return request
        }
    }

    enum Update {
        case level(Double)
        case waiting
        case settling(Double)
        case rejected
    }

    enum Release {
        case native(allowLighting: Bool)
        case closedLid
        case openedLid(automaticLevel: Double?)
    }

    private let device: io_service_t
    private var native: Sample?
    private var lastWrite: Sample?
    private var pendingWrite: (sample: Sample, deadline: TimeInterval)?
    private var recentOverrides: [TimeInterval] = []
    private var lastLidRelight = -Double.infinity
    private var settling: (sample: Sample, until: TimeInterval)?

    init?() {
        var match = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("bklb-backlight"))
        if match == 0 {
            match = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("bklb-backlight@0"))
        }
        guard match != 0 else { return nil }
        guard IOObjectConformsTo(match, "AppleARMPWMDevice") != 0 else {
            IOObjectRelease(match)
            return nil
        }
        device = match
    }

    deinit { IOObjectRelease(device) }

    func read() -> Sample? {
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(device, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let values = properties?.takeRetainedValue() as? [String: Any],
              let high = (values["high-period"] as? NSNumber)?.uint64Value,
              let low = (values["low-period"] as? NSNumber)?.uint64Value,
              let clock = (values["pwm-frequency"] as? NSNumber)?.uint64Value,
              let enabled = (values["enabled"] as? NSNumber)?.boolValue,
              high < 1_000_000, low < 1_000_000, high + low > 1, clock >= high + low
        else { return nil }
        return Sample(high: high, low: low, clock: clock, enabled: enabled)
    }

    var automaticLevel: Double? {
        let sample = lastWrite == nil && pendingWrite == nil ? read() : native
        guard let sample, sample.enabled else { return nil }
        return sample.level
    }

    func update(keepEnabledAtZero: Bool = false, keepNativeEnabledAtZero: Bool = false,
                allowDisplayHandoff: Bool = false, relightAfterLidBlank: Bool = false,
                continueEffectDuringHandoff: Bool = false, smoothAnimatedOverrides: Bool = false,
                reapplyLidLevel: Bool = false, _ requestedLevel: (Double) -> Double) -> Update {
        let now = ProcessInfo.processInfo.systemUptime
        guard let current = read() else { return .waiting }
        let wasOn = lastWrite?.enabled ?? pendingWrite?.sample.enabled ?? false
        let canRelight = relightAfterLidBlank && !smoothAnimatedOverrides && wasOn && !current.enabled
            && now - lastLidRelight >= 0.45
        // Leave four native frame intervals after the last distinct brightness write.
        let settleTime = smoothAnimatedOverrides ? 4 * 0.020 : 0.16
        if canRelight {
            // A lid transition can blank the emitter once. Reapply the current
            // output immediately, then back off if macOS keeps overriding it.
            lastLidRelight = now
            pendingWrite = nil
            settling = nil
            lastWrite = nil
        }
        if reapplyLidLevel {
            settling = nil
            pendingWrite = nil
        }
        if continueEffectDuringHandoff && !smoothAnimatedOverrides { settling = nil }
        if !allowDisplayHandoff { settling = nil }
        if let settling {
            if current != settling.sample { return waitForDisplay(current, at: now, settleTime: settleTime) }
            guard now >= settling.until else { return .settling(current.level) }
            self.settling = nil
        }
        if let pendingWrite {
            if current.matches(pendingWrite.sample) {
                lastWrite = current
                self.pendingWrite = nil
            } else {
                // Wait for readback without resending a command that may cycle the LED.
                if smoothAnimatedOverrides {
                    if now < pendingWrite.deadline && current == lastWrite { return .waiting }
                    return waitForDisplay(current, at: now, settleTime: settleTime)
                } else if continueEffectDuringHandoff {
                    self.pendingWrite = nil
                } else {
                    if now < pendingWrite.deadline { return .waiting }
                    if allowDisplayHandoff { return waitForDisplay(current, at: now) }
                    return .rejected
                }
            }
        }

        if !canRelight && current != lastWrite {
            if allowDisplayHandoff, lastWrite != nil, !reapplyLidLevel,
               smoothAnimatedOverrides || !continueEffectDuringHandoff {
                return waitForDisplay(current, at: now, settleTime: settleTime)
            }
            if !reapplyLidLevel, !continueEffectDuringHandoff, let lastWrite, current.enabled != lastWrite.enabled {
                recentOverrides.removeAll { now - $0 > 0.45 }
                recentOverrides.append(now)
                if recentOverrides.count >= 2 { return .rejected }
            }
            if !continueEffectDuringHandoff || current.enabled { native = current }
            lastWrite = nil
        }
        let automatic = native?.level ?? current.level
        let keepBreathing = keepNativeEnabledAtZero && automatic > 0
        var target = current.settingLevel(requestedLevel(automatic), keepEnabledAtZero: keepEnabledAtZero || keepBreathing)
        if target == current {
            guard reapplyLidLevel && target.enabled else { return .level(current.level) }
            // Force the emitter to accept a fresh duty value even if the registry shows
            // the old value. The next frame returns to the exact requested level.
            if target.high > 1 {
                target = Sample(high: target.high - 1, low: target.low + 1,
                                clock: target.clock, enabled: true)
            }
        }
        guard write(target) else {
            if allowDisplayHandoff, let observed = read(), observed != current {
                return waitForDisplay(observed, at: now, settleTime: settleTime)
            }
            return .rejected
        }
        if let observed = read(), observed.matches(target) {
            lastWrite = observed
            return .level(observed.level)
        }

        pendingWrite = (target, now + 0.065)
        return .waiting
    }

    private func waitForDisplay(_ sample: Sample, at time: TimeInterval, settleTime: TimeInterval = 0.16) -> Update {
        native = sample
        lastWrite = nil
        pendingWrite = nil
        settling = (sample, time + settleTime)
        return .settling(sample.level)
    }

    // If macOS has written a fresh value, let it keep that value.
    func restore(_ release: Release = .native(allowLighting: true)) {
        defer {
            native = nil
            lastWrite = nil
            pendingWrite = nil
            settling = nil
            recentOverrides.removeAll()
            lastLidRelight = -.infinity
        }
        guard let current = read(),
              current == lastWrite || pendingWrite.map({ current.matches($0.sample) }) == true
        else { return }
        let target: Sample?
        switch release {
        case let .native(allowLighting):
            target = native.flatMap { !$0.enabled || allowLighting ? $0 : nil }
        case .closedLid:
            target = current.settingLevel(0)
        case let .openedLid(automaticLevel):
            target = automaticLevel.map { current.settingLevel($0) }
        }
        if let target, current != target { _ = write(target) }
    }

    private func write(_ sample: Sample) -> Bool {
        IORegistryEntrySetCFProperties(device, sample.properties() as CFDictionary) == KERN_SUCCESS
    }
}
