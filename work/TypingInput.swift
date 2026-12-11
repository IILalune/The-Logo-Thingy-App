import AppKit
import CoreGraphics
import Foundation

enum TypingLimits {
    static let countdown = 1.0...30.0
    static let keysToPeak = 1...200
    static let response = 0.15...1.2
}

struct KeyCountdown {
    private var presses: [TimeInterval] = []

    mutating func add(at time: TimeInterval) {
        guard time.isFinite else { return }
        // A Test key click can arrive before a queued keyboard event.
        if let index = presses.lastIndex(where: { $0 <= time }) {
            presses.insert(time, at: index + 1)
        } else {
            presses.insert(time, at: 0)
        }
        if presses.count > 2_048 { presses.removeFirst() }
    }

    mutating func activeCount(at time: TimeInterval, lifetime: TimeInterval) -> Int {
        let expired = presses.prefix(while: { time - $0 >= lifetime }).count
        if expired > 0 { presses.removeFirst(expired) }
        return presses.count
    }
}

// Both event monitors run on the main run loop and forward only the time of each press.
final class TypingInput {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var localMonitor: Any?
    private var generation = 0
    private let onPress: @MainActor (TimeInterval) -> Void

    init(onPress: @escaping @MainActor (TimeInterval) -> Void) {
        self.onPress = onPress
    }

    var isGlobal: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start(allowGlobal: Bool = true) {
        stop()
        if allowGlobal, CGPreflightListenEventAccess(), startGlobal() { return }

        startLocalIfNeeded()
    }

    // Keep the local monitor alive if macOS cannot create a global tap yet.
    func retryGlobal() -> Bool {
        if isGlobal { return true }
        guard CGPreflightListenEventAccess() else {
            startLocalIfNeeded()
            return false
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
            if isGlobal { return true }
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            CFMachPortInvalidate(tap)
            self.tap = nil
            self.source = nil
        }
        guard startGlobal() else {
            startLocalIfNeeded()
            return false
        }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
        return isGlobal
    }

    private func startLocalIfNeeded() {
        guard localMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.recordPress()
            return event
        }
    }

    func stop() {
        generation &+= 1
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        localMonitor = nil
        source = nil
        tap = nil
    }

    private func startGlobal() -> Bool {
        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<TypingInput>.fromOpaque(context).takeUnretainedValue()
                if type == .keyDown {
                    monitor.recordPress()
                } else if (type == .tapDisabledByTimeout || type == .tapDisabledByUserInput),
                          let tap = monitor.tap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }
        self.tap = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func recordPress() {
        let time = ProcessInfo.processInfo.systemUptime
        // Return the original event before performing main-thread hardware work.
        let generation = self.generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.generation == generation else { return }
            self.onPress(time)
        }
    }

    deinit { stop() }
}
