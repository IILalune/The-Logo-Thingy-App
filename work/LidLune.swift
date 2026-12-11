import AppKit
import ApplicationServices
import AVFoundation
import Combine
import CoreAudio
import SwiftUI
import CoreGraphics
import ServiceManagement

enum Effect: String, CaseIterable, Identifiable {
    case steady = "Still"
    case breathe = "Breathe"
    case pulse = "Pulse"
    case typing = "Typing"
    var id: Self { self }
    var icon: String {
        switch self {
        case .steady: "circle.fill"
        case .breathe: "water.waves"
        case .pulse: "waveform.path"
        case .typing: "keyboard"
        }
    }
    var description: String {
        switch self {
        case .steady: "Holds a steady glow at the selected brightness."
        case .breathe: "Slowly fades the logo in and out."
        case .pulse: "Repeats a quicker light pulse."
        case .typing: "Brightens with active keystrokes, then fades."
        }
    }
}

enum BrightnessMode: String, CaseIterable, Identifiable {
    case automatic = "Auto"
    case manual = "Manual"
    case battery = "Battery"
    var id: Self { self }
}

enum MusicStyle: String, CaseIterable, Identifiable {
    case beat = "Beat"
    case lead = "Lead"
    var id: Self { self }
}

enum MusicControlMode: String, CaseIterable, Identifiable {
    case automatic = "Auto Detect"
    case manual = "Manual"
    var id: Self { self }
}

enum MusicPreset: String, CaseIterable, Identifiable {
    case automatic = "Auto Detect"
    case rap = "Rap"
    case trap = "Trap"
    case bass = "Bass"
    case jazz = "Jazz"
    case edm = "High energy EDM"
    case pop = "Pop"
    case rock = "Rock"
    case house = "House"
    case lofi = "Lo-fi"
    case classical = "Classical"
    case rnb = "R&B"
    case funk = "Funk"
    case acoustic = "Acoustic"
    case ambient = "Ambient"
    case drumAndBass = "Drum & Bass"
    case custom = "Custom"
    var id: Self { self }
    var settings: (rate: Double, depth: Double, drop: Double, kick: Double, snare: Double, decay: Double)? {
        switch self {
        case .automatic: (5.0, 0.82, 0.60, 1.0, 1.0, 0.15)
        case .rap: (2.4, 0.90, 0.55, 1.0, 0.95, 0.15)
        case .trap: (2.8, 0.95, 0.85, 1.0, 0.75, 0.18)
        case .bass: (3.2, 1.0, 1.0, 1.0, 0.55, 0.16)
        case .jazz: (3.0, 0.82, 0.70, 0.80, 1.0, 0.20)
        case .edm: (4.2, 1.0, 1.0, 1.0, 0.85, 0.10)
        case .pop: (2.8, 0.78, 0.50, 0.90, 0.90, 0.16)
        case .rock: (3.4, 0.90, 0.55, 0.85, 1.0, 0.14)
        case .house: (3.0, 0.85, 0.70, 1.0, 0.65, 0.16)
        case .lofi: (2.0, 0.58, 0.25, 0.85, 0.70, 0.23)
        case .classical: (1.8, 0.52, 0.35, 0.65, 0.80, 0.25)
        case .rnb: (2.4, 0.72, 0.45, 1.0, 0.80, 0.19)
        case .funk: (3.6, 0.82, 0.40, 0.90, 1.0, 0.13)
        case .acoustic: (2.1, 0.58, 0.25, 0.75, 0.85, 0.21)
        case .ambient: (1.4, 0.42, 0.30, 0.80, 0.65, 0.28)
        case .drumAndBass: (4.8, 0.95, 0.80, 1.0, 0.95, 0.11)
        case .custom: nil
        }
    }
    var detail: String {
        switch self {
        case .automatic: "Follows detected kick and snare accents."
        case .rap: "Keeps the groove on kick and snare."
        case .trap: "Follows deep kicks and strong drops; skips many quick hats."
        case .bass: "Favors low hits and gives drops extra punch."
        case .jazz: "Follows softer snare accents and dynamic rises."
        case .edm: "Responds quickly to driving beats and big drops."
        case .pop: "Balances the beat with a softer glow."
        case .rock: "Follows energetic drums and snare accents."
        case .house: "Emphasizes steady kicks and flowing grooves."
        case .lofi: "Gentle, unhurried accents for laid-back tracks."
        case .classical: "Soft, restrained accents for dynamic passages."
        case .rnb: "Smooth low-end grooves and softer accents."
        case .funk: "Follows lively kick and snare rhythms."
        case .acoustic: "Gentle accents for organic instruments."
        case .ambient: "A calm glow with restrained accents."
        case .drumAndBass: "Quick accents for fast drums and bass."
        case .custom: "Use the sliders below to shape your own response."
        }
    }
}

// Space the slider in CIE lightness steps, using PWM duty as the luminance estimate.
enum ManualLightness {
    private static let knee = 6.0 / 29
    private static let scale = 116 / (3 * knee * knee)

    static func output(for level: Double) -> Double {
        let level = max(0, min(1, level)) * 100
        if level <= 8 { return level / scale }
        let adjusted = (level + 16) / 116
        return adjusted * adjusted * adjusted
    }

    static func level(for output: Double) -> Double {
        let output = max(0, min(1, output))
        let lightness = output <= knee * knee * knee ? output * scale : 116 * cbrt(output) - 16
        return lightness / 100
    }
}

struct BrightnessRamp {
    private(set) var level: Double
    private var velocity = 0.0
    private var lastTime: TimeInterval

    init(level: Double, at time: TimeInterval) {
        self.level = level
        lastTime = time
    }

    mutating func advance(toward target: Double, at time: TimeInterval, rate: Double = 15) -> Double {
        let elapsed = max(0, time - lastTime)
        lastTime = time
        // A critically damped curve keeps both brightness and its rate continuous while dragging.
        let delta = level - target
        let slope = velocity + rate * delta
        let decay = exp(-rate * elapsed)
        level = max(0, min(1, target + (delta + slope * elapsed) * decay))
        velocity = (velocity - rate * slope * elapsed) * decay
        if abs(level - target) < 0.00045 && abs(velocity) < 0.007 {
            level = target
            velocity = 0
        }
        return level
    }
}

enum NotificationFlashCount: Int, CaseIterable, Identifiable {
    case two = 2
    case three = 3
    var id: Self { self }
}

struct NotificationFlash {
    private static let rise = 0.12
    private static let fall = 0.20
    private static let gap = 0.10
    private static let interval = rise + fall + gap
    let startedAt: TimeInterval
    let target: Double
    let count: NotificationFlashCount
    var duration: TimeInterval { Double(count.rawValue) * Self.interval - Self.gap }

    init(at time: TimeInterval, from lightness: Double, count: NotificationFlashCount) {
        startedAt = time
        self.count = count
        // Leave visible contrast even when Still is already near full brightness.
        target = lightness >= 0.80 ? 0.42 : 1
    }

    func weight(at time: TimeInterval) -> Double {
        let elapsed = time - startedAt
        guard elapsed >= 0, elapsed < duration else { return 0 }
        let phase = elapsed.truncatingRemainder(dividingBy: Self.interval)
        let progress = phase < Self.rise ? phase / Self.rise : 1 - (phase - Self.rise) / Self.fall
        let clamped = max(0, min(1, progress))
        return clamped * clamped * (3 - 2 * clamped)
    }
}

struct ReactiveLight {
    let audio: Double
    let musicStill: (brightness: Double, blend: Double)?
    let flash: NotificationFlash?
    let time: TimeInterval

    var active: Bool { audio > 0 || musicStill != nil || flash != nil }

    func output(over base: Double) -> Double {
        guard active else { return base }
        let level = ManualLightness.level(for: base)
        // Music is an overlay, not a multiplier of the user's Still/Manual
        // level. A strong hit may therefore reach full logo output even when
        // the resting level is intentionally low; silence still returns to it.
        var mixed = musicStill.map {
            level + (max(level, $0.brightness) - level) * $0.blend
        } ?? level
        mixed += (1 - mixed) * 0.90 * audio
        if let flash { mixed += (flash.target - mixed) * flash.weight(at: time) }
        return ManualLightness.output(for: mixed)
    }
}

enum MicrophoneStatus: Equatable {
    case paused, waitingForUse, requesting, permissionRequired, listening, unavailable
}

enum MusicStatus: Equatable {
    case off, connecting, listening, unavailable
}

private enum SavedSetting {
    static func number(_ key: String, fallback: Double, range: ClosedRange<Double>) -> Double {
        let value = UserDefaults.standard.object(forKey: key) as? Double ?? fallback
        return value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : fallback
    }
}

enum LidDisplayRoute {
    case inactive
    case builtIn
    case clamshell

    static func resolve(lidClosed: Bool, builtInAwake: Bool, externalAwake: Bool,
                        sleeping: Bool, clamshellEnabled: Bool, keepsMacAwake: Bool = false) -> Self {
        if sleeping { return .inactive }
        if lidClosed { return clamshellEnabled && (externalAwake || keepsMacAwake) ? .clamshell : .inactive }
        return builtInAwake ? .builtIn : .inactive
    }
}

struct ClosedStillRefresh {
    let startedAt: TimeInterval
    private var appliedFirst = false
    private var appliedAfterDaemon = false

    init(startedAt: TimeInterval) { self.startedAt = startedAt }

    mutating func isDue(at time: TimeInterval, daemonClosed: Bool) -> Bool {
        if !appliedFirst {
            appliedFirst = true
            return true
        }
        guard !appliedAfterDaemon, time >= startedAt + 0.20,
              daemonClosed || time >= startedAt + 0.55 else { return false }
        appliedAfterDaemon = true
        return true
    }

    var finished: Bool { appliedAfterDaemon }
}

@MainActor
final class LogoModel: ObservableObject {
    private let system = LogoHardware()
    private let pwm = LogoPWM()

    @Published private(set) var enabled = false
    @Published private(set) var logoControlAllowed = UserDefaults.standard.bool(forKey: "LogoControlAllowed")
    @Published private(set) var effect =
        Effect(rawValue: UserDefaults.standard.string(forKey: "SelectedEffect") ?? "") ?? .steady
    @Published private var breatheSpeed = SavedSetting.number("BreatheSpeed", fallback: 1, range: 0.6...1.4)
    @Published private var pulseSpeed = SavedSetting.number("PulseSpeed", fallback: 1, range: 0.6...4.5)
    @Published private(set) var pulseDepth = SavedSetting.number("PulseDepth", fallback: 0.46, range: 0.15...0.70)
    @Published private(set) var brightnessMode =
        BrightnessMode(rawValue: UserDefaults.standard.string(forKey: "BrightnessMode") ?? "") ?? .automatic
    @Published private(set) var brightness = SavedSetting.number("ManualBrightness", fallback: 0.18, range: 0...1)
    @Published private(set) var batteryLevel: Double?
    @Published private(set) var level = 0.0
    @Published private(set) var error: String?
    @Published private(set) var outputSuspended = false
    @Published private(set) var preparingManual = false
    @Published private(set) var keyLifetime = SavedSetting.number("TypingCountdown", fallback: 12, range: TypingLimits.countdown)
    @Published private(set) var keysToPeak = min(200, max(1, UserDefaults.standard.object(forKey: "TypingKeysToPeak") as? Int ?? 105))
    @Published private(set) var typingResponse = SavedSetting.number("TypingResponse", fallback: 0.30, range: TypingLimits.response)
    @Published private(set) var activeKeys = 0
    @Published private(set) var typingAcrossApps = false
    @Published private(set) var showInMenuBar = UserDefaults.standard.bool(forKey: "ShowInMenuBar")
    @Published private(set) var loginItemStatus = SMAppService.mainApp.status
    @Published private(set) var loginItemError: String?
    @Published private(set) var clamshellEnabled = UserDefaults.standard.bool(forKey: "ClamshellEnabled")
    @Published private(set) var clamshellPower: LidPowerStatus?
    @Published private(set) var notificationFlashes = UserDefaults.standard.bool(forKey: "NotificationFlashes")
    @Published private(set) var notificationFlashCount =
        NotificationFlashCount(rawValue: UserDefaults.standard.integer(forKey: "NotificationFlashCount")) ?? .two
    @Published private(set) var notificationAccess = false
    @Published private(set) var reactToMicrophone = UserDefaults.standard.bool(forKey: "ReactToMicrophone")
    @Published private(set) var microphoneStatus = MicrophoneStatus.paused
    @Published private(set) var reactToMusic = UserDefaults.standard.bool(forKey: "ReactToMusic")
    @Published private(set) var musicStatus = MusicStatus.off
    @Published private(set) var musicSensitivity =
        UserDefaults.standard.object(forKey: "MusicSensitivity") as? Double ?? 1.0
    @Published private(set) var leadSensitivity = SavedSetting.number("MusicLeadSensitivity", fallback: 1, range: 0.5...2)
    @Published private(set) var musicBeatEmphasis =
        UserDefaults.standard.object(forKey: "MusicFlashDepth") as? Double ?? 0.85
    @Published private(set) var musicFlashRate =
        UserDefaults.standard.object(forKey: "MusicFlashRate") as? Double ?? 2.0
    @Published private(set) var musicDropImpact =
        UserDefaults.standard.object(forKey: "MusicDropImpact") as? Double ?? 0.75
    @Published private(set) var musicPreset =
        MusicPreset(rawValue: UserDefaults.standard.string(forKey: "MusicPreset") ?? "") ?? .custom
    @Published private(set) var musicStyle =
        MusicStyle(rawValue: UserDefaults.standard.string(forKey: "MusicStyle") ?? "") ?? .beat
    @Published private(set) var musicControlMode =
        MusicControlMode(rawValue: UserDefaults.standard.string(forKey: "MusicControlMode") ?? "") ?? .automatic

    private lazy var lidPower = LidPowerSession { [weak self] status in
        guard let self, self.clamshellPower != status else { return }
        self.clamshellPower = status
        if status?.keepsMacAwake == true { self.screenConfigurationChanged() }
    }

    private enum LogoPowerOwner {
        case macOS, manual, closedAuto
    }

    private let logoPowerRecovery = LogoPowerRecovery()
    private let lidGateRecovery = LogoPowerRecovery(.logoGate)
    private let mappingRecovery = LogoPowerRecovery(.logoMapping)
    private var originalLogoMode: Int?
    private var requestedLogoEnabled = UserDefaults.standard.object(forKey: "LogoIlluminationEnabled") as? Bool ?? true
    private var requestingLogoControl = false
    private var logoPowerOwner = LogoPowerOwner.macOS
    private var drivesManualPower: Bool { logoPowerOwner == .manual }
    private var closedAutoTakeoverAttempted = false
    private var closedAutoTakeoverStartedAt = -Double.infinity
    private var waitingForDarkStart = false
    private var manualDarkDeadline = 0.0
    private var nativePowerOnUntil: TimeInterval?
    private var playback: Task<Void, Never>?
    private var windowOpen = false
    private var hideMenuWhenWindowOpens = false
    private var controlsActive: Bool { windowOpen || showInMenuBar }
    private var sleeping = false
    private var closedLidActive = false
    private var lastOpenAutoLevel: Double?
    private var closedAutoLevel: Double?
    private var reopeningAutoRamp: BrightnessRamp?
    private var closedStillRefresh: ClosedStillRefresh?
    private enum ClosedLogoWake {
        case waiting(since: TimeInterval)
        case fading(until: TimeInterval, animatedHandoff: Bool)
        case awake
        case fallback

        var holdsNativeGate: Bool {
            switch self {
            case .fading, .awake: true
            case .waiting, .fallback: false
            }
        }

        var usesFallback: Bool {
            if case .fallback = self { return true }
            return false
        }

        var isTransitioning: Bool {
            switch self {
            case .waiting, .fading: true
            case .awake, .fallback: false
            }
        }
    }
    private var closedLogoWake: ClosedLogoWake?
    private var waitingForDisplay = false
    private var displayGapStartedAt: TimeInterval?
    private var releasedForDisplayGap = false
    private var lidHandoffUntil = -Double.infinity
    private var lidFade: (from: Double, started: TimeInterval, duration: TimeInterval)?
    private var effectTime: TimeInterval = 0
    private var lastFrame: TimeInterval?
    private var unavailableSince: TimeInterval?
    private var outputRecovery: Task<Void, Never>?
    private var recoveryAttempts = 0
    private var recoveryStartedAt: TimeInterval?
    private var brightnessRamp: BrightnessRamp?
    private var nextBatteryRead = -Double.infinity
    private var hasManualLevel = UserDefaults.standard.object(forKey: "ManualBrightness") != nil
    private var lastSteadyWrite = -Double.infinity
    private var typingInput: TypingInput?
    private var countdown = KeyCountdown()
    private var typingRamp: BrightnessRamp?
    private var bannerMonitor: NotificationBannerMonitor?
    private var notificationFlash: NotificationFlash?
    private var nextNotificationFlash = -Double.infinity
    private var microphoneInput: MicrophoneInput?
    private var microphoneActivityMonitor: MicrophoneActivityMonitor?
    private var externalMicrophone: AudioDeviceID?
    private var microphonePermissionRequest: Task<Void, Never>?
    private var microphoneRestart: Task<Void, Never>?
    private var microphoneRamp: BrightnessRamp?
    private var musicInput: MusicInput?
    private var musicRamp: BrightnessRamp?
    private var musicMixRamp: BrightnessRamp?
    private var musicPeakReference = 0.42
    private var lastAudibleMusicAt = -Double.infinity
    private var lastMusicFrame = -Double.infinity
    private var previousBeat = 0.0
    private var previousDrop = 0.0
    private var previousMusicEnergy = 0.0
    private var midrangeRhythm = MidrangeRhythmDetector()
    private var beatAccent = 0.0
    private var dropAccent = 0.0
    private var lastBeatAccent = -Double.infinity
    private var lastDropAccent = -Double.infinity
    private var nativeReactiveOverride = false
    private var nextNativeReaction = -Double.infinity

    init() {
        originalLogoMode = system?.mode
        restoreNativeMapping()
        if system?.hasPendingBrightnessRecovery == true { _ = mappingRecovery.start() }
        if logoControlAllowed && !requestedLogoEnabled, let mode = system?.mode, mode != 0 {
            if logoPowerRecovery.start(restorePowerOn: originalLogoMode != 0) {
                if system?.setEnabled(false) != true {
                    logoPowerRecovery.finish(restore: false)
                    error = "Could not apply the saved Off setting. macOS is controlling the logo."
                }
            } else {
                error = "Could not safely apply the saved Off setting. macOS is controlling the logo."
            }
        }
        refresh()
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sleep() }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.clamshellEnabled && self.enabled && !self.sleeping {
                    self.screenConfigurationChanged()
                } else {
                    self.sleep()
                }
            }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sleeping = false
                self?.refresh()
                self?.start()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenConfigurationChanged() }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let window = notification.object as? NSWindow, window.title == productName else { return }
                self?.closeWindow()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.startTyping(recheckPermission: true)
                self?.refreshLoginItem()
                self?.refreshReactiveInputs()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    var available: Bool { system?.mode != nil }
    var recoveringOutput: Bool { outputRecovery != nil }
    var effectsAvailable: Bool { pwm != nil }

    private var displayRoute: LidDisplayRoute {
        let closed = LidPowerHardware.readLidClosed() ?? (system?.lidClosed == true)
        if closed, enabled, clamshellEnabled, !sleeping, clamshellPower?.keepsMacAwake == true { return .clamshell }

        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success
        else { return .inactive }
        let awake = displays.prefix(Int(count)).filter { CGDisplayIsAsleep($0) == 0 }
        let builtInAwake = awake.contains { CGDisplayIsBuiltin($0) != 0 }
        if enabled, clamshellEnabled, closedLidActive, !sleeping, !builtInAwake,
           holdsAutoInClamshell || brightnessMode == .battery || hasAnimatedOutput,
           clamshellPower?.keepsMacAwake == true || awake.contains(where: { CGDisplayIsBuiltin($0) == 0 }) {
            // Retain the closed-lid level until the built-in panel can take over.
            return .clamshell
        }
        return LidDisplayRoute.resolve(
            lidClosed: closed,
            builtInAwake: builtInAwake,
            externalAwake: awake.contains { CGDisplayIsBuiltin($0) == 0 },
            sleeping: sleeping, clamshellEnabled: enabled && clamshellEnabled,
            keepsMacAwake: clamshellPower?.keepsMacAwake == true
        )
    }

    private var displayAwake: Bool { displayRoute != .inactive }

    private func followDisplayRoute() -> Bool {
        let route = displayRoute
        guard route != .inactive else { return false }
        let wasWaiting = waitingForDisplay
        let wasReleased = releasedForDisplayGap
        waitingForDisplay = false
        displayGapStartedAt = nil
        releasedForDisplayGap = false

        switch route {
        case .inactive:
            break
        case .builtIn:
            if closedLidActive {
                closedLidActive = false
                let closedLevel = closedAutoLevel
                closedAutoLevel = nil
                releaseClosedLogoWake(keepFadePrepared: usesNativeLidFade)
                closedAutoTakeoverAttempted = false
                if logoPowerOwner == .closedAuto {
                    // Drop the old PWM claim without writing darkness during the handback.
                    pwm?.restore(.openedLid(automaticLevel: nil))
                    restoreNativeLogoPower()
                }
                if directBrightnessTarget == nil && effect == .steady {
                    pwm?.restore(.openedLid(automaticLevel: lastOpenAutoLevel))
                    system?.refreshDisplayMapping()
                    lidFade = nil
                } else {
                    prepareLidHandoff(afterRelease: wasReleased)
                    if directBrightnessTarget == nil, let closedLevel {
                        reopeningAutoRamp = BrightnessRamp(level: closedLevel, at: ProcessInfo.processInfo.systemUptime)
                    }
                }
            } else if wasWaiting {
                prepareLidHandoff(afterRelease: wasReleased)
            }
            if clamshellEnabled, reopeningAutoRamp == nil, let automatic = pwm?.automaticLevel, automatic > 0 {
                lastOpenAutoLevel = automatic
            }
            prepareNativeLidFade()
        case .clamshell:
            if !closedLidActive {
                closedLidActive = true
                closedAutoTakeoverAttempted = false
                let liveAutoLevel = system?.lidClosed == false ? pwm?.automaticLevel : nil
                closedAutoLevel = reopeningAutoRamp?.level ?? lastOpenAutoLevel ?? liveAutoLevel
                reopeningAutoRamp = nil
                preparingManual = false
                prepareLidHandoff(afterRelease: wasReleased)
                armClosedLogoWake()
            } else if wasWaiting {
                prepareLidHandoff(afterRelease: wasReleased)
                if wasReleased { armClosedLogoWake() }
            }
        }
        if wasReleased { refreshReactiveInputs() }
        return true
    }

    private var cyclesOnItsOwn: Bool { effect == .breathe || effect == .pulse }
    private var hasAnimatedOutput: Bool { effect != .steady }
    private var directBrightnessTarget: Double? {
        switch brightnessMode {
        case .automatic: nil
        case .manual: brightness
        case .battery: batteryLevel
        }
    }
    private var holdsAutoInClamshell: Bool { enabled && clamshellEnabled && directBrightnessTarget == nil }
    private var usesNativeLidFade: Bool {
        // Still needs the native emitter gate while physically closed, even when
        // the Manual slider supplies the requested duty.
        holdsAutoInClamshell
            || (enabled && clamshellEnabled && (hasAnimatedOutput || closedLidActive || brightnessMode == .battery)
                && logoPowerOwner == .macOS)
    }
    private let nativeLidFadeDuration = 1.25
    private let nativeAnimatedLidFadeDuration = 0.10

    @discardableResult
    private func prepareNativeLidFade() -> Bool {
        guard usesNativeLidFade, let system else { return false }
        if lidGateRecovery.isActive { return true }
        guard lidGateRecovery.start() else { return false }
        // Slow the daemon's move toward darkness before the lid event arrives.
        // The lid override can then reverse the fade while the emitter is still lit.
        system.setLogoFadeDuration(nativeLidFadeDuration)
        return true
    }

    private func finishNativeLidFade(restoreClosedGate: Bool = false) {
        guard lidGateRecovery.isActive else { return }
        let reset = system?.setLogoFadeDuration(0) == true
        if restoreClosedGate { system?.restoreClosedLogoGate() }
        lidGateRecovery.finish(restore: !reset)
    }

    private func armClosedLogoWake() {
        if closedLidActive && usesNativeLidFade && closedLogoWake == nil {
            let now = ProcessInfo.processInfo.systemUptime
            closedLogoWake = .waiting(since: now)
            if effect == .steady { closedStillRefresh = ClosedStillRefresh(startedAt: now) }
        }
    }

    private func followNativeClosedLogoWake(at time: TimeInterval, manualLevel: Double) -> Bool {
        guard closedLidActive, usesNativeLidFade,
              let closedLogoWake, let system else { return false }

        switch closedLogoWake {
        case let .waiting(since):
            let lidAcknowledged = system.lidClosed
            if !lidAcknowledged && time - since < 0.72 {
                // Stop racing the first daemon frames while it processes the physical lid event.
                return effect == .steady || (hasAnimatedOutput && time - since < 0.10)
            }
            if logoPowerOwner == .closedAuto { restoreNativeLogoPower() }
            let needsAutoLevel = holdsAutoInClamshell && closedAutoLevel == nil
            var quickAnimatedHandoff = false
            var gateOpened = false
            if lidAcknowledged && prepareNativeLidFade() {
                let emitterIsWarm = (system.logoFadeLevel ?? 0) >= 0.85
                quickAnimatedHandoff = hasAnimatedOutput && !needsAutoLevel && emitterIsWarm
                    && system.setLogoFadeDuration(nativeAnimatedLidFadeDuration)
                gateOpened = system.openLogoGateWithLidClosed()
                if quickAnimatedHandoff { system.setLogoFadeDuration(nativeLidFadeDuration) }
            }
            if gateOpened {
                closedStillRefresh = nil
                if hasAnimatedOutput && !needsAutoLevel {
                    // The effect clock keeps running while the daemon finishes its final frames.
                    let nativeSettle = quickAnimatedHandoff ? nativeAnimatedLidFadeDuration + 0.065 : 2.15
                    self.closedLogoWake = .fading(until: time + nativeSettle, animatedHandoff: true)
                    return true
                }
                // Give the native emitter its normal fade to wake the hardware. The
                // following blend approaches the saved Auto level from actual output.
                self.closedLogoWake = .fading(until: time + (needsAutoLevel ? 2.15 : 1.36), animatedHandoff: false)
                return true
            }
            finishNativeLidFade()
            if closedAutoLevel == nil { closedAutoLevel = pwm?.read()?.storedLevel }
            self.closedLogoWake = .fallback
        case let .fading(until, animatedHandoff):
            if animatedHandoff && hasAnimatedOutput {
                if time < until { return true }
                self.closedLogoWake = .awake
                // Discard the previous PWM claim and ease from the daemon's last visible level.
                pwm?.restore(.openedLid(automaticLevel: nil))
                let observed = pwm?.read()?.level ?? ManualLightness.output(for: level)
                beginLidHandoff(duration: animatedBlendDuration(from: observed, manualLevel: manualLevel))
                return false
            }
            let needsAutoLevel = holdsAutoInClamshell && closedAutoLevel == nil
            if needsAutoLevel {
                let nativeReady = (system.logoFadeLevel ?? 0) >= 0.995
                let observed = pwm?.read()
                if time < until && (!nativeReady || observed?.enabled != true) { return true }
                closedAutoLevel = observed?.level
            } else if time < until && effect == .steady {
                return true
            }
            self.closedLogoWake = .awake
            if effect == .steady || needsAutoLevel {
                pwm?.restore(.openedLid(automaticLevel: nil))
                beginLidHandoff()
            } else {
                lidHandoffUntil = until
            }
        case .awake, .fallback:
            break
        }
        return false
    }

    private func releaseClosedLogoWake(keepFadePrepared: Bool = false) {
        let ownsGate = closedLogoWake?.holdsNativeGate == true
        closedLogoWake = nil
        closedStillRefresh = nil
        if !keepFadePrepared {
            finishNativeLidFade(restoreClosedGate: ownsGate && LidPowerHardware.readLidClosed() != false)
        }
    }

    private func shouldReapplyClosedStill(at time: TimeInterval) -> Bool {
        guard closedLidActive, holdsAutoInClamshell, effect == .steady,
              var refresh = closedStillRefresh, pwm?.read() != nil
        else { return false }

        let due = refresh.isDue(at: time, daemonClosed: system?.lidClosed == true)
        closedStillRefresh = refresh.finished ? nil : refresh
        return due
    }

    private func prepareLidHandoff(afterRelease: Bool) {
        if holdsAutoInClamshell || (hasAnimatedOutput && !afterRelease) {
            // Keep the running effect and use the captured Auto ceiling during the handoff.
            lidHandoffUntil = ProcessInfo.processInfo.systemUptime + (hasAnimatedOutput ? 2.0 : 1.2)
            lidFade = nil
        } else {
            beginLidHandoff()
        }
    }

    private func beginLidHandoff(duration: TimeInterval = 0.42) {
        let now = ProcessInfo.processInfo.systemUptime
        lidHandoffUntil = now + 1.2
        lidFade = (pwm?.read()?.level ?? ManualLightness.output(for: level), now, duration)
    }

    private func animatedBlendDuration(from output: Double, manualLevel: Double) -> TimeInterval {
        let trough = effect == .pulse ? 1 - pulseDepth : 0
        let automaticPeak = closedAutoLevel ?? reopeningAutoRamp?.level ?? lastOpenAutoLevel ?? output
        let minimum = directBrightnessTarget != nil ? ManualLightness.output(for: manualLevel * trough)
            : automaticPeak * trough
        let maximum = directBrightnessTarget != nil ? ManualLightness.output(for: manualLevel) : automaticPeak
        let from = ManualLightness.level(for: output)
        let distance = max(abs(from - ManualLightness.level(for: minimum)),
                           abs(from - ManualLightness.level(for: maximum)))
        // Smoothstep peaks at 1.5 times its average slope. Limit the blend's
        // extra lightness change while leaving the underlying waveform speed intact.
        return max(0.12, 1.5 * distance / 2.8)
    }

    private func blendLidOutput(_ output: Double, at time: TimeInterval) -> Double {
        guard let lidFade else { return output }
        let progress = min(1, max(0, (time - lidFade.started) / lidFade.duration))
        guard progress < 1 else {
            self.lidFade = nil
            return output
        }
        let ease = progress * progress * (3 - 2 * progress)
        let from = ManualLightness.level(for: lidFade.from)
        let to = ManualLightness.level(for: output)
        return ManualLightness.output(for: from + (to - from) * ease)
    }

    @discardableResult
    private func waitForDisplayHandoff() -> Bool {
        guard controlsActive, enabled, !sleeping, playback != nil,
              clamshellEnabled || closedLidActive || waitingForDisplay
        else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        if !waitingForDisplay {
            waitingForDisplay = true
            displayGapStartedAt = now
            unavailableSince = nil
        }
        // The display list can momentarily be empty on either edge of the handoff.
        // Keep the last frame and the clock during that gap, then release if it is real.
        let grace = hasAnimatedOutput || holdsAutoInClamshell || brightnessMode == .battery ? 0.72 : 0
        if !releasedForDisplayGap && (!clamshellEnabled || now - (displayGapStartedAt ?? now) >= grace) {
            if closedLidActive || logoPowerOwner != .macOS { pwm?.restore(.closedLid) }
            else if nativeReactiveOverride { pwm?.restore(.native(allowLighting: false)) }
            if logoPowerOwner == .closedAuto { restoreNativeLogoPower() }
            releaseClosedLogoWake()
            releasedForDisplayGap = true
            stopReactiveInputs()
            lastFrame = nil
            publishLevel(0)
        }
        return true
    }

    func setClamshellEnabled(_ value: Bool) {
        guard enabled else { return }
        clamshellEnabled = value
        UserDefaults.standard.set(value, forKey: "ClamshellEnabled")
        screenConfigurationChanged()
        if !value {
            releaseClosedLogoWake()
            lidPower.stop()
            if !closedLidActive { lastOpenAutoLevel = nil }
        }
        updateNow()
    }

    func refresh() {
        guard logoControlAllowed else {
            if enabled { enabled = false }
            publishLevel(0)
            return
        }
        guard requestedLogoEnabled else {
            if enabled { enabled = false; stop(allowLighting: false) }
            publishLevel(0)
            return
        }
        guard let mode = system?.mode else { return }
        if logoPowerOwner != .macOS, mode != 0 {
            let startingClosedPower = logoPowerOwner == .closedAuto &&
                ProcessInfo.processInfo.systemUptime - closedAutoTakeoverStartedAt < 0.25
            if !startingClosedPower { finishDirectPower(restore: false) }
        }
        let systemEnabled = logoPowerOwner != .macOS || mode != 0
        if systemEnabled != enabled {
            enabled = systemEnabled
            if !systemEnabled { stop(allowLighting: false) }
        }
        if playback == nil { publishLevel(enabled && displayAwake ? pwm?.read()?.level ?? 0 : 0) }
    }

    func open() {
        windowOpen = true
        if NSApp.activationPolicy() == .accessory {
            NSApp.setActivationPolicy(.regular)
        }
        if hideMenuWhenWindowOpens {
            hideMenuWhenWindowOpens = false
            setShowInMenuBar(false)
        }
        refreshLoginItem()
        refresh()
        start()
        startTyping(recheckPermission: true)
        if !UserDefaults.standard.bool(forKey: "LogoControlDecisionMade") {
            DispatchQueue.main.async { [weak self] in self?.requestLogoControl() }
        }
    }

    func close() {
        guard logoControlAllowed else {
            windowOpen = false
            if mappingRecovery.isActive { mappingRecovery.finish(restore: true) }
            return
        }
        outputRecovery?.cancel()
        outputRecovery = nil
        windowOpen = false
        let openLid = LidPowerHardware.readLidClosed() == false
        stop(allowLighting: openLid, releasingOnQuit: true)
        if logoPowerOwner != .macOS {
            if originalLogoMode == 0 { finishDirectPower(restore: false) }
            else { restoreNativeLogoPower() }
        }
        if let originalLogoMode, let current = system?.mode,
           (current == 0) != (originalLogoMode == 0) {
            _ = system?.setEnabled(originalLogoMode != 0)
        }
        if originalLogoMode != 0 && openLid {
            // Refresh the native curve without writing another persistent
            // on/off override after macOS has already taken control.
            system?.refreshDisplayMapping()
        }
        if logoPowerRecovery.isActive {
            let restored = system?.mode.map { ($0 == 0) == (originalLogoMode == 0) } ?? false
            logoPowerRecovery.finish(restore: !restored)
        }
        if mappingRecovery.isActive { mappingRecovery.finish(restore: true) }
    }

    private func closeWindow() {
        windowOpen = false
        guard showInMenuBar else {
            close()
            return
        }
        // Wait until AppKit has finished closing the window before hiding its Dock icon.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.windowOpen, self.showInMenuBar else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func setShowInMenuBar(_ value: Bool) {
        guard showInMenuBar != value else { return }
        showInMenuBar = value
        UserDefaults.standard.set(value, forKey: "ShowInMenuBar")
        if controlsActive { updateNow() } else { close() }
    }

    func hideMenuBarWhenControlsOpen() {
        if windowOpen {
            setShowInMenuBar(false)
        } else {
            hideMenuWhenWindowOpens = true
        }
    }

    var opensAtLogin: Bool { loginItemStatus == .enabled || loginItemStatus == .requiresApproval }

    func refreshLoginItem() {
        loginItemStatus = SMAppService.mainApp.status
        if loginItemStatus == .enabled { loginItemError = nil }
    }

    func setOpensAtLogin(_ value: Bool) {
        refreshLoginItem()
        loginItemError = nil
        guard value != opensAtLogin else { return }
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            refreshLoginItem()
            if value != opensAtLogin {
                loginItemError = value ? "Couldn’t enable Open at login." : "Couldn’t disable Open at login."
            }
        }
        refreshLoginItem()
    }

    func setEnabled(_ value: Bool) {
        if value && !logoControlAllowed {
            requestLogoControl()
            return
        }
        guard value != enabled else { return }
        outputRecovery?.cancel()
        outputRecovery = nil
        recoveryAttempts = 0
        recoveryStartedAt = nil
        error = nil
        outputSuspended = false
        if !value, let mode = system?.mode, mode != 0,
           !(logoPowerRecovery.isActive || logoPowerRecovery.start(restorePowerOn: originalLogoMode != 0)) {
            error = "Could not safely turn the logo off."
            return
        }
        if value, brightnessMode == .battery { refreshBatteryLevel(at: ProcessInfo.processInfo.systemUptime, force: true) }
        if value, directBrightnessTarget != nil, system?.mode == 0,
           pwm != nil,
           (logoPowerRecovery.isActive || logoPowerRecovery.start(restorePowerOn: originalLogoMode != 0)) {
            // Keep the automatic driver off during this Manual session, so there is no
            // competing native ramp through the ambient brightness on startup.
            logoPowerOwner = .manual
            let now = ProcessInfo.processInfo.systemUptime
            waitingForDarkStart = true
            manualDarkDeadline = now + 1.3
            enabled = true
            requestedLogoEnabled = true
            UserDefaults.standard.set(true, forKey: "LogoIlluminationEnabled")
            brightnessRamp = BrightnessRamp(level: 0, at: now)
            typingRamp = BrightnessRamp(level: 0, at: now)
            updateNow()
            return
        }
        if system?.setEnabled(value) == true {
            enabled = value
            requestedLogoEnabled = value
            UserDefaults.standard.set(value, forKey: "LogoIlluminationEnabled")
            if value {
                nativePowerOnUntil = ProcessInfo.processInfo.systemUptime + 1.12
                updateNow()
            } else {
                nativePowerOnUntil = nil
                stop(allowLighting: false)
                if logoPowerOwner != .macOS { finishDirectPower(restore: false, keepRecovery: true) }
            }
        } else {
            error = "macOS rejected the logo setting."
            refresh()
        }
    }

    private func requestLogoControl() {
        guard !logoControlAllowed, !requestingLogoControl else { return }
        requestingLogoControl = true
        defer { requestingLogoControl = false }
        let alert = NSAlert()
        alert.messageText = "Allow The Logo Thingy to control the logo light?"
        alert.informativeText = "The app can change the logo’s brightness and run effects. Keep Off leaves your Mac’s current logo behavior alone. This is an in-app choice; macOS does not offer a separate LED control permission."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Keep Off")
        alert.addButton(withTitle: "Allow Control")
        let choice = alert.runModal()
        UserDefaults.standard.set(true, forKey: "LogoControlDecisionMade")
        guard choice == .alertSecondButtonReturn else { return }
        UserDefaults.standard.set(true, forKey: "LogoControlAllowed")
        logoControlAllowed = true
        requestedLogoEnabled = true
        UserDefaults.standard.set(true, forKey: "LogoIlluminationEnabled")
        refresh()
        if enabled { start() }
        else { setEnabled(true) }
    }

    private func finishDirectPower(restore: Bool, keepRecovery: Bool = false) {
        logoPowerOwner = .macOS
        waitingForDarkStart = false
        if !keepRecovery { logoPowerRecovery.finish(restore: restore) }
    }

    private func restoreNativeLogoPower() {
        finishDirectPower(restore: system?.setEnabled(true) != true)
    }

    private func restoreNativeMapping() {
        guard let system else { return }
        if system.restoreBrightnessMapping() { mappingRecovery.finish(restore: false) }
    }

    private func takeOverBlankedClosedLogo(at time: TimeInterval) {
        guard holdsAutoInClamshell, closedLidActive, logoPowerOwner == .macOS,
              !closedAutoTakeoverAttempted, let sample = pwm?.read(), !sample.enabled || sample.high == 0 else { return }
        // If macOS has already blanked the LED, pause its native output until reopening.
        // A closed-lid effect that is still lit keeps running without a takeover fade.
        closedAutoTakeoverAttempted = true
        guard system?.mode != 0,
              logoPowerRecovery.start(restorePowerOn: originalLogoMode != 0) else { return }
        guard system?.setEnabled(false) == true else {
            logoPowerRecovery.finish(restore: false)
            return
        }
        logoPowerOwner = .closedAuto
        closedAutoTakeoverStartedAt = time
        // Forget the native driver's pending write without changing the emitter.
        pwm?.restore(.openedLid(automaticLevel: nil))
    }

    func choose(_ value: Effect) {
        guard value != effect else {
            if outputSuspended { retryOutput() }
            return
        }
        outputRecovery?.cancel()
        outputRecovery = nil
        recoveryAttempts = 0
        recoveryStartedAt = nil
        error = nil
        outputSuspended = false
        if effect == .typing { stopTyping() }
        if value == .steady, directBrightnessTarget != nil {
            let now = ProcessInfo.processInfo.systemUptime
            let observed = ManualLightness.level(for: pwm?.read()?.level ?? 0)
            brightnessRamp = BrightnessRamp(level: observed, at: now)
            lastSteadyWrite = -.infinity
        }
        effect = value
        UserDefaults.standard.set(value.rawValue, forKey: "SelectedEffect")
        effectTime = 0
        lastFrame = nil
        if value == .steady && directBrightnessTarget == nil && !closedLidActive { pwm?.restore() }
        if value == .steady { reopeningAutoRamp = nil }
        if usesNativeLidFade { armClosedLogoWake() } else { releaseClosedLogoWake() }
        updateNow()
    }

    func setBrightnessMode(_ value: BrightnessMode) {
        guard value != brightnessMode else { return }
        outputRecovery?.cancel()
        outputRecovery = nil
        recoveryAttempts = 0
        recoveryStartedAt = nil
        error = nil
        outputSuspended = false
        let closedStill = closedLidActive && clamshellEnabled && effect == .steady
        if value == .manual, !hasManualLevel {
            let factor = waveFactor()
            let visibleLevel = nativeReactiveOverride ? pwm?.automaticLevel : pwm?.read()?.level
            let observed = closedStill && (visibleLevel ?? 0) == 0
                ? closedAutoLevel ?? lastOpenAutoLevel : visibleLevel
            if factor > 0.05, let observed, !closedStill || observed > 0 {
                let level = ManualLightness.level(for: observed)
                brightness = min(1, (level / factor * 100).rounded() / 100)
                hasManualLevel = true
                UserDefaults.standard.set(brightness, forKey: "ManualBrightness")
            }
        }
        if value == .battery {
            // Ask macOS for a new reading when choosing the mode, even if output is off.
            refreshBatteryLevel(at: ProcessInfo.processInfo.systemUptime, force: true)
        }
        brightnessMode = value
        UserDefaults.standard.set(value.rawValue, forKey: "BrightnessMode")
        prepareBrightnessSource()
        updateNow()
    }

    private func refreshBatteryLevel(at time: TimeInterval, force: Bool = false) {
        guard force || time >= nextBatteryRead else { return }
        nextBatteryRead = time + 5
        let reading = LidPowerHardware.batteryLevel
        // Hold the last valid percentage if the power source briefly disappears at wake.
        guard let reading, reading != batteryLevel else { return }
        let acquiredBattery = batteryLevel == nil && brightnessMode == .battery
        batteryLevel = reading
        if acquiredBattery { prepareBrightnessSource() }
    }

    private func prepareBrightnessSource() {
        reopeningAutoRamp = nil
        preparingManual = false
        brightnessRamp = nil
        typingRamp = nil
        if directBrightnessTarget != nil && logoPowerOwner == .closedAuto {
            if closedLidActive && clamshellEnabled && effect == .steady {
                restoreNativeLogoPower()
                releaseClosedLogoWake()
            } else {
                logoPowerOwner = .manual
            }
        }
        if directBrightnessTarget == nil {
            if drivesManualPower {
                if closedLidActive {
                    logoPowerOwner = .closedAuto
                    closedAutoTakeoverStartedAt = ProcessInfo.processInfo.systemUptime
                    restoreNativeMapping()
                } else {
                    pwm?.restore(.openedLid(automaticLevel: nil))
                    // Restore the real screen mapping before waking its native
                    // controller; waking it against the flat Manual map can latch
                    // the last logo duty instead of following screen changes.
                    restoreNativeMapping()
                    restoreNativeLogoPower()
                    system?.refreshDisplayMapping()
                    nativePowerOnUntil = ProcessInfo.processInfo.systemUptime + 1.12
                }
            } else if !closedLidActive {
                pwm?.restore()
                restoreNativeMapping()
                if enabled { system?.refreshDisplayMapping() }
            } else {
                restoreNativeMapping()
            }
        }
        if usesNativeLidFade { armClosedLogoWake() } else { releaseClosedLogoWake() }
    }

    func setBrightness(_ value: Double) {
        let adjusted = min(1, max(0, value))
        guard adjusted != brightness else { return }
        brightness = adjusted
        hasManualLevel = true
        UserDefaults.standard.set(adjusted, forKey: "ManualBrightness")
        // The playback task is already advancing the brightness ramp at 12 ms
        // while its target changes. Avoid blocking pointer tracking on IORegistry.
        if playback == nil { updateNow() }
    }

    var speed: Double { effect == .pulse ? pulseSpeed : breatheSpeed }
    var speedRange: ClosedRange<Double> { 0.6...(effect == .pulse ? 4.5 : 1.4) }
    var fastPulse: Bool { effect == .pulse && speed > 3 }

    func setSpeed(_ value: Double) {
        advanceClock(to: ProcessInfo.processInfo.systemUptime)
        let adjusted = min(max(value, speedRange.lowerBound), speedRange.upperBound)
        switch effect {
        case .steady, .typing: break
        case .breathe:
            breatheSpeed = adjusted
            UserDefaults.standard.set(adjusted, forKey: "BreatheSpeed")
        case .pulse:
            pulseSpeed = adjusted
            UserDefaults.standard.set(adjusted, forKey: "PulseSpeed")
        }
    }

    func setPulseDepth(_ value: Double) {
        pulseDepth = min(max(value, 0.15), 0.70)
        UserDefaults.standard.set(pulseDepth, forKey: "PulseDepth")
        updateNow()
    }

    func setKeyLifetime(_ seconds: Double) {
        guard seconds.isFinite else { return }
        keyLifetime = min(max(seconds, TypingLimits.countdown.lowerBound), TypingLimits.countdown.upperBound)
        UserDefaults.standard.set(keyLifetime, forKey: "TypingCountdown")
        updateNow()
    }

    func setKeysToPeak(_ keys: Int) {
        keysToPeak = min(max(keys, TypingLimits.keysToPeak.lowerBound), TypingLimits.keysToPeak.upperBound)
        UserDefaults.standard.set(keysToPeak, forKey: "TypingKeysToPeak")
        updateNow()
    }

    func setTypingResponse(_ seconds: Double) {
        guard seconds.isFinite else { return }
        typingResponse = min(max(seconds, TypingLimits.response.lowerBound), TypingLimits.response.upperBound)
        UserDefaults.standard.set(typingResponse, forKey: "TypingResponse")
        updateNow()
    }

    func enableTypingAcrossApps() {
        if CGPreflightListenEventAccess() || CGRequestListenEventAccess() {
            // Recreate only the listener, preserving the user's macOS permission.
            typingInput = nil
            typingAcrossApps = false
            startTyping()
            if typingAcrossApps { return }
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func testKey() { recordKey(at: ProcessInfo.processInfo.systemUptime) }

    func setNotificationFlashes(_ enabled: Bool) {
        guard enabled != notificationFlashes else { return }
        notificationFlashes = enabled
        UserDefaults.standard.set(enabled, forKey: "NotificationFlashes")
        refreshNotificationMonitor()
    }

    func setNotificationFlashCount(_ count: NotificationFlashCount) {
        guard count != notificationFlashCount else { return }
        notificationFlashCount = count
        UserDefaults.standard.set(count.rawValue, forKey: "NotificationFlashCount")
    }

    func requestNotificationAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if !AXIsProcessTrustedWithOptions(options as CFDictionary),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshNotificationMonitor()
    }

    private func refreshNotificationMonitor() {
        guard notificationFlashes else {
            bannerMonitor = nil
            return
        }
        let trusted = AXIsProcessTrusted()
        if notificationAccess != trusted { notificationAccess = trusted }
        guard trusted, playback != nil, !releasedForDisplayGap else {
            bannerMonitor = nil
            return
        }
        if bannerMonitor == nil {
            bannerMonitor = NotificationBannerMonitor { [weak self] in
                guard self?.notificationFlashes == true else { return }
                self?.testNotificationFlash()
            } onPermissionLost: { [weak self] in
                guard let self else { return }
                self.bannerMonitor = nil
                self.refreshNotificationMonitor()
            }
        }
    }

    func testNotificationFlash() {
        let now = ProcessInfo.processInfo.systemUptime
        guard playback != nil, !waitingForDisplay, displayAwake, now >= nextNotificationFlash else { return }
        let flash = NotificationFlash(at: now, from: level, count: notificationFlashCount)
        nextNotificationFlash = now + flash.duration + 0.18
        notificationFlash = flash
        render(at: now, force: true)
    }

    func setReactToMicrophone(_ enabled: Bool) {
        guard enabled != reactToMicrophone else { return }
        reactToMicrophone = enabled
        UserDefaults.standard.set(enabled, forKey: "ReactToMicrophone")
        if !enabled {
            microphonePermissionRequest?.cancel()
            microphonePermissionRequest = nil
            stopMicrophone()
            return
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            microphoneStatus = .requesting
            microphonePermissionRequest = Task { [weak self] in
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                guard let self, !Task.isCancelled else { return }
                self.microphonePermissionRequest = nil
                self.refreshMicrophone()
            }
        } else {
            refreshMicrophone()
        }
    }

    func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshReactiveInputs() {
        refreshNotificationMonitor()
        refreshMicrophone()
        refreshMusic()
    }

    func setReactToMusic(_ value: Bool) {
        guard reactToMusic != value else { return }
        reactToMusic = value
        UserDefaults.standard.set(value, forKey: "ReactToMusic")
        if value {
            musicStatus = .connecting
            // Let SwiftUI commit the switch before Core Audio sets up its tap.
            DispatchQueue.main.async { [weak self] in self?.refreshMusic() }
        } else {
            stopMusic(transitionToBase: true)
            updateNow()
        }
    }

    func setMusicSensitivity(_ value: Double) {
        musicSensitivity = min(2, max(0.5, value))
        UserDefaults.standard.set(musicSensitivity, forKey: "MusicSensitivity")
    }

    func setLeadSensitivity(_ value: Double) {
        guard value.isFinite else { return }
        leadSensitivity = min(2, max(0.5, value))
        UserDefaults.standard.set(leadSensitivity, forKey: "MusicLeadSensitivity")
    }

    func setMusicBeatEmphasis(_ value: Double) {
        musicBeatEmphasis = min(1, max(0, value))
        musicPreset = .custom
        saveMusicProfile()
    }

    func setMusicFlashRate(_ value: Double) {
        musicFlashRate = min(8, max(1, value))
        musicPreset = .custom
        saveMusicProfile()
    }

    func setMusicDropImpact(_ value: Double) {
        musicDropImpact = min(1, max(0, value))
        musicPreset = .custom
        saveMusicProfile()
    }

    func setMusicPreset(_ value: MusicPreset) {
        musicPreset = value
        if let settings = value.settings {
            musicFlashRate = settings.rate
            musicBeatEmphasis = settings.depth
            musicDropImpact = settings.drop
        }
        saveMusicProfile()
    }

    private func saveMusicProfile() {
        let defaults = UserDefaults.standard
        defaults.set(musicPreset.rawValue, forKey: "MusicPreset")
        defaults.set(musicFlashRate, forKey: "MusicFlashRate")
        defaults.set(musicBeatEmphasis, forKey: "MusicFlashDepth")
        defaults.set(musicDropImpact, forKey: "MusicDropImpact")
    }

    func setMusicStyle(_ value: MusicStyle) {
        musicStyle = value
        UserDefaults.standard.set(value.rawValue, forKey: "MusicStyle")
        beatAccent = 0
        dropAccent = 0
        previousBeat = 0
        previousDrop = 0
        previousMusicEnergy = 0
        midrangeRhythm = MidrangeRhythmDetector()
    }

    func setMusicControlMode(_ value: MusicControlMode) {
        musicControlMode = value
        midrangeRhythm = MidrangeRhythmDetector()
        UserDefaults.standard.set(value.rawValue, forKey: "MusicControlMode")
    }

    private func refreshMusic() {
        guard reactToMusic, playback != nil, !releasedForDisplayGap else {
            stopMusic()
            return
        }
        guard musicInput == nil, musicStatus != .unavailable else { return }
        guard let input = MusicInput() else {
            musicStatus = .unavailable
            return
        }
        musicInput = input
        musicStatus = .listening
    }

    func retryMusic() {
        stopMusic()
        refreshMusic()
    }

    private func stopMusic(transitionToBase: Bool = false) {
        musicInput?.stop()
        musicInput = nil
        if !transitionToBase {
            musicRamp = nil
            musicMixRamp = nil
            musicPeakReference = 0.42
        }
        lastAudibleMusicAt = -.infinity
        beatAccent = 0
        dropAccent = 0
        previousBeat = 0
        previousDrop = 0
        previousMusicEnergy = 0
        midrangeRhythm = MidrangeRhythmDetector()
        lastMusicFrame = -.infinity
        lastBeatAccent = -.infinity
        musicStatus = .off
    }

    private func refreshMicrophone() {
        guard reactToMicrophone, microphonePermissionRequest == nil else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            stopMicrophone(status: .permissionRequired)
            return
        }
        guard playback != nil, !releasedForDisplayGap else {
            stopMicrophone()
            return
        }
        if microphoneActivityMonitor == nil {
            microphoneStatus = .waitingForUse
            microphoneActivityMonitor = MicrophoneActivityMonitor { [weak self] device in
                guard !Task.isCancelled else { return }
                self?.updateMicrophoneActivity(device)
            }
        }
        guard let device = externalMicrophone, microphoneInput == nil, microphoneRestart == nil else { return }
        guard MicrophoneActivity.activeDefaultInput() == device else {
            microphoneStatus = .waitingForUse
            return
        }
        guard let input = MicrophoneInput(device: device, onConfigurationChange: { [weak self] in
            self?.restartMicrophone()
        }) else {
            microphoneStatus = .unavailable
            return
        }
        // Capture startup can take long enough for an external mic session to end.
        guard MicrophoneActivity.activeDefaultInput() == device else {
            input.stop()
            microphoneStatus = .waitingForUse
            return
        }
        microphoneInput = input
        microphoneStatus = .listening
    }

    private func updateMicrophoneActivity(_ device: AudioDeviceID?) {
        guard microphoneActivityMonitor != nil else { return }
        if device != externalMicrophone {
            externalMicrophone = device
            releaseMicrophone(status: .waitingForUse)
        }
        if device != nil, microphoneStatus == .waitingForUse { refreshMicrophone() }
    }

    private func restartMicrophone() {
        releaseMicrophone(status: .waitingForUse)
        microphoneRestart = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            guard let self else { return }
            self.microphoneRestart = nil
            self.refreshMicrophone()
        }
    }

    private func stopMicrophone(status: MicrophoneStatus = .paused) {
        microphoneActivityMonitor = nil
        externalMicrophone = nil
        releaseMicrophone(status: status)
    }

    private func releaseMicrophone(status: MicrophoneStatus) {
        microphoneRestart?.cancel()
        microphoneRestart = nil
        microphoneInput?.stop()
        microphoneInput = nil
        if microphoneStatus != status { microphoneStatus = status }
    }

    private func stopReactiveInputs() {
        bannerMonitor = nil
        notificationFlash = nil
        nextNotificationFlash = -.infinity
        stopMicrophone(status: microphoneStatus == .requesting ? .requesting : .paused)
        microphoneRamp = nil
        stopMusic()
        nativeReactiveOverride = false
    }

    private func reactiveLight(at time: TimeInterval) -> ReactiveLight {
        if let flash = notificationFlash, time - flash.startedAt >= flash.duration { notificationFlash = nil }
        let incoming = microphoneInput?.level ?? 0
        if incoming > 0, microphoneRamp == nil { microphoneRamp = BrightnessRamp(level: 0, at: time) }
        let rate = incoming >= (microphoneRamp?.level ?? 0) ? 32.0 : 11.0
        let smoothed = microphoneRamp?.advance(toward: incoming, at: time, rate: rate) ?? 0
        if smoothed == 0 && incoming == 0 { microphoneRamp = nil }
        let music = musicInput?.frame ?? .silent
        let auto = musicControlMode == .automatic
        let settings = (auto ? MusicPreset.automatic : musicPreset).settings
        let sensitivity = auto ? 1.0 : musicSensitivity
        let emphasis = auto ? 0.82 : musicBeatEmphasis
        let dropImpact = auto ? 0.60 : musicDropImpact
        let flashRate = auto ? 5.0 : musicFlashRate
        let drop = music.drop
        let elapsed = lastMusicFrame.isFinite ? max(0, time - lastMusicFrame) : 0
        lastMusicFrame = time
        let midrangeBeat = auto && musicStyle == .beat
            ? midrangeRhythm.update(level: music.lead, elapsed: elapsed) : 0
        let beat = max(music.kick * (settings?.kick ?? 1),
                       music.snare * (settings?.snare ?? 1), midrangeBeat * 0.85)
        beatAccent *= exp(-elapsed / (settings?.decay ?? 0.11))
        dropAccent *= exp(-elapsed / 0.20)
        let strongDrop = drop > previousDrop + 0.04 && drop > 0.12
        let jazzRise = !auto && musicPreset == .jazz && music.energy - previousMusicEnergy > 0.10 && beat > 0.08
        if (strongDrop || jazzRise) && time - lastDropAccent >= 0.24 {
            let accent = jazzRise ? max(drop, min(1, (music.energy - previousMusicEnergy) * 2.5)) : drop
            dropAccent = max(dropAccent, accent)
            if jazzRise { beatAccent = max(beatAccent, accent * 0.75) }
            lastDropAccent = time
        }
        if (beat > previousBeat + 0.025 && beat > 0.06 &&
            time - lastBeatAccent >= 1 / flashRate) ||
           (strongDrop && time - lastBeatAccent >= 0.10) {
            beatAccent = max(beatAccent, beat + dropImpact * drop * 0.90)
            lastBeatAccent = time
        }
        previousBeat = beat
        previousDrop = drop
        previousMusicEnergy = music.energy
        let musicTarget: Double
        let silent = music.energy < 0.005 && music.kick < 0.005 &&
            music.snare < 0.005 && music.lead < 0.005 && music.drop < 0.005
        if musicInput != nil && !silent {
            lastAudibleMusicAt = time
            if musicMixRamp == nil { musicMixRamp = BrightnessRamp(level: 0, at: time) }
        }
        if silent { beatAccent = 0; dropAccent = 0 }
        switch musicStyle {
        case .beat:
            musicTarget = silent ? 0 : min(1, sensitivity *
                (0.35 * music.energy + emphasis * 0.95 * beatAccent))
        case .lead:
            let leadGain = auto ? 1.0 : leadSensitivity
            musicTarget = silent ? 0 : min(1, sensitivity *
                (0.16 * music.energy + emphasis * 0.78 * min(1, music.lead * leadGain) +
                 dropImpact * 0.95 * dropAccent))
        }
        if musicTarget > 0, musicRamp == nil { musicRamp = BrightnessRamp(level: 0, at: time) }
        let currentMusicLevel = musicRamp?.level ?? 0
        let currentOutputFraction = min(1, currentMusicLevel / musicPeakReference)
        let targetReference = max(musicTarget, musicPeakReference)
        let targetOutputFraction = min(1, musicTarget / targetReference)
        let musicRate = musicTarget >= currentMusicLevel ? 20.0
            : 10.0 + 24.0 * currentOutputFraction * currentOutputFraction +
              8.0 * max(0, currentOutputFraction - targetOutputFraction)
        let musicLevel = musicRamp?.advance(toward: musicTarget, at: time, rate: musicRate) ?? 0
        musicPeakReference = MusicResponse.reference(previous: musicPeakReference, target: musicTarget, elapsed: elapsed)
        if musicLevel == 0 && musicTarget == 0 { musicRamp = nil }
        let musicActive = musicInput != nil && effect == .steady
        let mixTarget = musicActive && time - lastAudibleMusicAt < 0.75 ? 1.0 : 0.0
        let musicMix = musicMixRamp?.advance(toward: mixTarget, at: time,
                                            rate: mixTarget > 0 ? 18 : 8) ?? 0
        if musicMix == 0 && mixTarget == 0 { musicMixRamp = nil }
        let stillMusic = effect == .steady && musicMixRamp != nil
        let normalizedMusic = min(1, musicLevel / musicPeakReference)
        return ReactiveLight(audio: stillMusic ? smoothed : max(smoothed, MusicResponse.brightness(for: musicLevel)),
                             musicStill: stillMusic ? (MusicResponse.brightness(for: normalizedMusic), musicMix) : nil,
                             flash: notificationFlash, time: time)
    }

    private func startTyping(recheckPermission: Bool = false) {
        guard controlsActive, enabled, effect == .typing, !outputSuspended, !sleeping else { return }
        if typingInput == nil {
            let monitor = TypingInput { [weak self] time in self?.recordKey(at: time) }
            typingInput = monitor
            monitor.start()
            typingAcrossApps = monitor.isGlobal
        } else if recheckPermission, let monitor = typingInput, !monitor.isGlobal {
            typingAcrossApps = monitor.retryGlobal()
        }
    }

    private func stopTyping() {
        typingInput = nil
        typingAcrossApps = false
        countdown = KeyCountdown()
        activeKeys = 0
        typingRamp = nil
    }

    private func recordKey(at time: TimeInterval) {
        let now = ProcessInfo.processInfo.systemUptime
        guard effect == .typing, playback != nil, !outputSuspended, now - time < keyLifetime else { return }
        let startsFromIdle = activeKeys == 0 && typingRamp?.level == 0
        if startsFromIdle { typingRamp = BrightnessRamp(level: 0, at: time) }
        countdown.add(at: time)
        if startsFromIdle && !waitingForDisplay { render(at: now) }
    }

    private func sleep() {
        guard logoControlAllowed else { sleeping = true; return }
        let savedPhase = clamshellEnabled && enabled && cyclesOnItsOwn ? effectTime : 0
        sleeping = true
        stop(allowLighting: false)
        effectTime = savedPhase
    }

    private func screenConfigurationChanged() {
        guard logoControlAllowed else { return }
        guard controlsActive else { return }
        if followDisplayRoute() {
            refresh()
            start()
        } else if !waitForDisplayHandoff() {
            stop(allowLighting: false)
        }
    }

    private func stop(allowLighting: Bool = true, releasingOnQuit: Bool = false) {
        playback?.cancel()
        playback = nil
        stopReactiveInputs()
        if effect == .typing { stopTyping() }
        lastFrame = nil
        effectTime = 0
        unavailableSince = nil
        brightnessRamp = nil
        preparingManual = false
        lastSteadyWrite = -Double.infinity
        waitingForDisplay = false
        displayGapStartedAt = nil
        releasedForDisplayGap = false
        lidHandoffUntil = -.infinity
        lidFade = nil
        let awake = allowLighting && displayAwake
        let release: LogoPWM.Release = releasingOnQuit && !closedLidActive && logoPowerOwner != .macOS
            ? .openedLid(automaticLevel: nil)
            : closedLidActive || logoPowerOwner != .macOS ? .closedLid : .native(allowLighting: awake)
        pwm?.restore(release)
        if logoPowerOwner == .closedAuto && enabled { restoreNativeLogoPower() }
        closedLidActive = false
        closedAutoLevel = nil
        reopeningAutoRamp = nil
        releaseClosedLogoWake()
        closedAutoTakeoverAttempted = false
        restoreNativeMapping()
        lidPower.stop()
        publishLevel(enabled && awake ? pwm?.read()?.level ?? 0 : 0)
    }

    private func start() {
        guard controlsActive, enabled, pwm != nil, !outputSuspended, !sleeping else { return }
        if clamshellEnabled { lidPower.start() }
        guard followDisplayRoute() else { return }
        startTyping()
        guard playback == nil else { return }
        playback = Task { [weak self] in
            var lastSystemCheck = -Double.infinity
            var lastModeCheck = -Double.infinity
            var lastTypingPermissionCheck = -Double.infinity
            while !Task.isCancelled {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let checkInterval = self.clamshellEnabled ? 0.035 : 0.20
                let lidJustClosed = self.clamshellEnabled && self.hasAnimatedOutput && !self.closedLidActive
                    && LidPowerHardware.readLidClosed() == true
                if self.waitingForDisplay || lidJustClosed || now - lastSystemCheck >= checkInterval {
                    lastSystemCheck = now
                    if !self.followDisplayRoute() {
                        guard self.waitForDisplayHandoff() else {
                            self.stop(allowLighting: false)
                            return
                        }
                        do { try await Task.sleep(for: .milliseconds(80)) } catch { return }
                        continue
                    }
                    if now - lastModeCheck >= 0.20 {
                        lastModeCheck = now
                        self.refresh()
                    }
                    guard self.enabled else { return }
                    if self.typingAcrossApps, self.typingInput?.isGlobal == false {
                        self.typingAcrossApps = false
                        self.startTyping(recheckPermission: true)
                    }
                    if self.effect == .typing, !self.typingAcrossApps, now - lastTypingPermissionCheck >= 1 {
                        lastTypingPermissionCheck = now
                        self.startTyping(recheckPermission: true)
                    }
                }
                self.render(at: now)
                do { try await Task.sleep(for: .milliseconds(self.frameInterval(at: now))) } catch { return }
            }
        }
        refreshReactiveInputs()
    }

    private func frameInterval(at time: TimeInterval) -> Int {
        if notificationFlash != nil || microphoneRamp != nil || musicRamp != nil ||
            musicMixRamp != nil || nativeReactiveOverride { return 12 }
        if musicInput != nil { return 25 }
        guard lidFade == nil, time >= lidHandoffUntil, !waitingForDarkStart, nativePowerOnUntil == nil,
              closedLogoWake?.isTransitioning != true, unavailableSince == nil, !preparingManual else { return 12 }
        switch effect {
        case .steady:
            let quietInterval = clamshellEnabled ? 35 : (microphoneInput == nil ? 85 : 45)
            guard let target = directBrightnessTarget else {
                return !clamshellEnabled && microphoneInput == nil ? 100 : quietInterval
            }
            return brightnessRamp?.level == target ? quietInterval : 12
        case .typing:
            return activeKeys == 0 && typingRamp?.level == 0 ? (clamshellEnabled ? 35 : 50) : 12
        case .breathe, .pulse:
            return 12
        }
    }

    private func updateNow() {
        start()
        guard playback != nil, displayAwake else { return }
        render(at: ProcessInfo.processInfo.systemUptime, force: true)
    }

    private func render(at time: TimeInterval, force: Bool = false) {
        guard let pwm else { return }
        if brightnessMode == .battery { refreshBatteryLevel(at: time) }
        if waitingForDarkStart {
            guard let sample = pwm.read() else {
                if time >= manualDarkDeadline { suspendOutput("The lid light did not become ready to turn on.") }
                return
            }
            if sample.enabled && time < manualDarkDeadline {
                publishLevel(sample.level)
                return
            }
            waitingForDarkStart = false
            let observed = ManualLightness.level(for: sample.level)
            brightnessRamp = BrightnessRamp(level: observed, at: time)
            typingRamp = BrightnessRamp(level: observed, at: time)
            lastFrame = nil
        }
        if let nativePowerOnUntil {
            if !closedLidActive && time < nativePowerOnUntil {
                publishLevel(pwm.read()?.level ?? 0)
                return
            }
            self.nativePowerOnUntil = nil
            if effect != .steady || directBrightnessTarget != nil { beginLidHandoff() }
        }
        let directTarget = directBrightnessTarget
        let typing = effect == .typing
        let continuingEffect = hasAnimatedOutput && clamshellEnabled && (closedLidActive || time < lidHandoffUntil)
        let nativeStill = directTarget == nil && effect == .steady && !closedLidActive
        let reaction = reactiveLight(at: time)
        let showReaction = reaction.active && (!nativeStill || time >= nextNativeReaction)
        if typing {
            let count = countdown.activeCount(at: time, lifetime: keyLifetime)
            if count != activeKeys { activeKeys = count }
        }
        if nativeStill && !showReaction {
            if nativeReactiveOverride {
                pwm.restore()
                nativeReactiveOverride = false
            }
            publishLevel(pwm.read()?.level ?? 0)
            return
        }
        nativeReactiveOverride = nativeStill

        advanceClock(to: time)
        let factor = waveFactor()
        var manualLevel = directTarget ?? 0
        if let directTarget {
            if !closedLidActive && !drivesManualPower {
                guard (mappingRecovery.isActive || mappingRecovery.start()),
                      system?.isolateManualBrightness() == true else {
                    suspendOutput("\(brightnessMode.rawValue) brightness paused because the display and logo could not be separated.")
                    return
                }
                let settled = system?.isManualMappingSettled == true
                if preparingManual == settled { preparingManual = !settled }
                if !settled && !continuingEffect {
                    let observed = pwm.read()?.level ?? 0
                    if let duration = lidFade?.duration { lidFade = (observed, time, duration) }
                    publishLevel(observed)
                    return
                }
            }
            if !typing {
                if brightnessRamp == nil {
                    let observed = pwm.read()?.level ?? ManualLightness.output(for: level)
                    let observedLevel = ManualLightness.level(for: observed)
                    let currentPeak = factor > 0.05 ? min(1, observedLevel / factor) : directTarget
                    brightnessRamp = BrightnessRamp(level: currentPeak, at: time)
                }
                let wasSettled = brightnessRamp?.level == directTarget
                manualLevel = brightnessRamp?.advance(toward: directTarget, at: time) ?? directTarget
                if effect == .steady {
                    if !force && !showReaction && lidFade == nil && wasSettled && time - lastSteadyWrite < 0.10 { return }
                    lastSteadyWrite = time
                }
            }
        }
        // Keep the driver at its lowest duty at the dark point of the fade.
        let breathing = effect == .breathe
        if typing, typingRamp == nil {
            let observed = ManualLightness.level(for: pwm.read()?.level ?? 0)
            typingRamp = BrightnessRamp(level: observed, at: time)
        }
        if followNativeClosedLogoWake(at: time, manualLevel: manualLevel) {
            if typing {
                _ = advanceTyping(towardAutoLevel: closedAutoLevel ?? lastOpenAutoLevel ?? 0, at: time)
            }
            publishLevel(pwm.read()?.level ?? 0)
            return
        }
        if closedLogoWake?.usesFallback != false {
            takeOverBlankedClosedLogo(at: time)
        }
        let holdClosedIdle = closedLidActive && (closedAutoLevel ?? 0) > 0 && (breathing || typing)
        let musicStill = (musicInput != nil || musicMixRamp != nil) && effect == .steady
        let standby = (directTarget != nil && (effect == .steady || breathing || typing)) || holdClosedIdle || musicStill
        let lidTransition = time < lidHandoffUntil
        let reapplyClosedStill = shouldReapplyClosedStill(at: time)
        let applied = pwm.update(keepEnabledAtZero: standby, keepNativeEnabledAtZero: breathing || typing || musicStill,
                                 allowDisplayHandoff: effect != .steady || closedLidActive || lidTransition || nativeStill,
                                 relightAfterLidBlank: continuingEffect ||
                                    (closedLidActive && (holdsAutoInClamshell || brightnessMode == .battery)),
                                 continueEffectDuringHandoff: continuingEffect,
                                 smoothAnimatedOverrides: continuingEffect,
                                 reapplyLidLevel: reapplyClosedStill) { native in
            var automatic = closedLidActive ? closedAutoLevel ?? native
                : (lidTransition && native == 0 ? lastOpenAutoLevel ?? native : native)
            if var reopeningAutoRamp {
                automatic = reopeningAutoRamp.advance(toward: automatic, at: time, rate: 8)
                self.reopeningAutoRamp = !lidTransition && reopeningAutoRamp.level == native ? nil : reopeningAutoRamp
            }
            let target = typing ? advanceTyping(towardAutoLevel: automatic, at: time)
                : directTarget != nil ? ManualLightness.output(for: manualLevel * factor) : automatic * factor
            return blendLidOutput(showReaction ? reaction.output(over: target) : target, at: time)
        }
        switch applied {
        case let .level(value):
            unavailableSince = nil
            if let recoveryStartedAt, time - recoveryStartedAt >= 1.0 {
                self.recoveryStartedAt = nil
                recoveryAttempts = 0
            }
            let atTypingZero = typing && typingRamp?.level == 0
            let isIdle = atTypingZero || (directTarget != nil && standby && !typing && manualLevel == 0)
            publishLevel(isIdle && lidFade == nil && !showReaction ? 0 : value)
        case let .settling(value):
            unavailableSince = nil
            lastFrame = time
            if continuingEffect {
                // A late native brightness update owns this frame. Ease back into
                // the running effect once its output settles.
                if typing {
                    let automatic = closedAutoLevel ?? reopeningAutoRamp?.level ?? lastOpenAutoLevel ?? value
                    _ = advanceTyping(towardAutoLevel: automatic, at: time)
                }
                lidFade = (value, time, animatedBlendDuration(from: value, manualLevel: manualLevel))
            } else {
                if closedLogoWake?.holdsNativeGate == true {
                    lidFade = (value, time, lidFade?.duration ?? 0.42)
                } else if holdsAutoInClamshell && (closedLidActive || lidTransition) {
                    lidFade = nil
                } else if lidTransition || lidFade != nil {
                    lidFade = (value, time, lidFade?.duration ?? 0.42)
                } else if !showReaction && !(clamshellEnabled && cyclesOnItsOwn) {
                    // During ordinary display adjustments, resume from the effect’s bright point.
                    effectTime = 0
                    let preview = ManualLightness.level(for: value)
                    if typing {
                        typingRamp = BrightnessRamp(level: preview, at: time)
                    } else if directTarget != nil {
                        brightnessRamp = BrightnessRamp(level: preview, at: time)
                    }
                }
            }
            publishLevel(value)
        case .waiting:
            if nativeStill { return }
            if let unavailableSince, time - unavailableSince >= 1.5 {
                recoverOutput("Logo control paused because the lid light stopped responding.")
            } else if unavailableSince == nil {
                unavailableSince = time
            }
        case .rejected:
            if nativeReactiveOverride {
                pwm.restore()
                nativeReactiveOverride = false
                notificationFlash = nil
                nextNativeReaction = time + 1.15
                publishLevel(pwm.read()?.level ?? 0)
            } else {
                recoverOutput("Logo control paused because the controller could not hold the requested level.")
            }
        }
    }

    func retryOutput() {
        outputRecovery?.cancel()
        outputRecovery = nil
        recoveryAttempts = 0
        recoveryStartedAt = nil
        outputSuspended = false
        error = nil
        updateNow()
    }

    private func recoverOutput(_ message: String) {
        guard recoveryAttempts < 3 else {
            suspendOutput(message)
            return
        }
        recoveryAttempts += 1
        let delay = [0.4, 0.9, 1.8][recoveryAttempts - 1]
        outputSuspended = true
        stop()
        error = "Reconnecting to the logo…"
        outputRecovery?.cancel()
        outputRecovery = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, self.enabled, self.controlsActive, !self.sleeping else { return }
            self.outputRecovery = nil
            self.outputSuspended = false
            self.error = nil
            self.recoveryStartedAt = ProcessInfo.processInfo.systemUptime
            self.updateNow()
        }
    }

    private func suspendOutput(_ message: String) {
        outputSuspended = true
        stop()
        error = message
    }

    private func advanceClock(to time: TimeInterval) {
        if let lastFrame { effectTime += max(0, time - lastFrame) * speed }
        lastFrame = time
    }

    private func advanceTyping(towardAutoLevel automatic: Double, at time: TimeInterval) -> Double {
        let peak = directBrightnessTarget ?? ManualLightness.level(for: automatic)
        let target = peak * min(1, Double(activeKeys) / Double(keysToPeak))
        // The critically damped ramp reaches about 95% of a step in the response time.
        let smoothed = typingRamp?.advance(toward: target, at: time, rate: 4.75 / typingResponse) ?? target
        return ManualLightness.output(for: smoothed)
    }

    private func waveFactor() -> Double {
        switch effect {
        case .steady, .typing:
            return effect == .steady ? 1 : 0
        case .breathe:
            let angle = (effectTime / 5.4) * 2 * Double.pi
            return (1 + cos(angle)) / 2
        case .pulse:
            let position = effectTime.truncatingRemainder(dividingBy: 1.8)
            guard position < 1.15 else { return 1 }
            let angle = (position / 1.15) * 2 * Double.pi
            return 1 - pulseDepth * (1 - cos(angle)) / 2
        }
    }

    private func publishLevel(_ output: Double) {
        let value = ManualLightness.level(for: output)
        if abs(level - value) >= 0.002 || (value == 0 && level != 0) { level = value }
    }
}

private let gold = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        ? NSColor(srgbRed: 0.98, green: 0.78, blue: 0.40, alpha: 1)
        : NSColor(srgbRed: 0.52, green: 0.32, blue: 0.09, alpha: 1)
})
private struct AppearanceBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var sky = false

    private var color: Color {
        if sky {
            return scheme == .dark ? Color(red: 0.055, green: 0.05, blue: 0.09)
                : Color(red: 0.28, green: 0.29, blue: 0.37)
        }
        return scheme == .dark ? Color(red: 0.085, green: 0.077, blue: 0.12)
            : Color(red: 0.965, green: 0.937, blue: 0.865)
    }

    var body: some View {
        color.animation(reduceMotion ? nil : .easeInOut(duration: 1.1), value: scheme)
    }
}
private func interfaceColorScheme(_ appearance: String) -> ColorScheme? {
    switch appearance {
    case "Light": .light
    case "Dark": .dark
    default: nil
    }
}
private let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
private let productName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "The Logo Thingy"
private let productByline = "A LaLune Dorée product"

struct PixelMoon: View, Animatable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var level: Double
    private let skyGold = Color(red: 0.98, green: 0.78, blue: 0.40)

    private static let crescent: [(x: Int, y: Int, shade: Double)] = {
        var pixels: [(Int, Int, Double)] = []
        for y in -10...10 {
            for x in -10...10 where x * x + y * y <= 92 && (x - 4) * (x - 4) + (y + 3) * (y + 3) > 69 {
                pixels.append((x, y, 1 - Double((x * x + y * y * 3) % 9) / 62))
            }
        }
        return pixels
    }()

    private static let cloud = [
        ".....111.......",
        "...1122211.....",
        ".112222222111..",
        "112222222222211",
        "..11111111111.."
    ]
    private static let rider = [
        ".......x........",
        "......xx........",
        ".....xxxxx......",
        "......xcx.......",
        ".....xxx.x......",
        "...xxx.x..xx....",
        ".xxxx..x....x...",
        "ffffbbbbbbbbbbb.",
        "..ff....x.x....."
    ]
    private static let balloon = [
        "..rrr..",
        ".rhrdr.",
        "rhrdddr",
        "rrddddr",
        ".rdddr.",
        "..rdr..",
        "...r...",
        "...s...",
        "..s....",
        "..s....",
        "...s..."
    ]
    private static let bird = [".xx...xx.", "x..x.x..x", "....x...."]
    private static let star = ["..x..", "..x..", "xxxxx", "..x..", "..x.."]

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion || scenePhase != .active)) { timeline in
            nightSky(at: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
        }
        .background {
            RadialGradient(colors: [skyGold.opacity(0.01 + 0.38 * pow(level, 1.28)), skyGold.opacity(0.06 * level), .clear],
                           center: .center, startRadius: 12, endRadius: 105)
        }
        .accessibilityHidden(true)
    }

    func nightSky(at time: TimeInterval) -> some View {
        Canvas { context, size in
            let unit = 5.0
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            drawClouds(in: context, size: size, time: time)
            let shine = level * level
            let moonGold = Color(red: 0.98 + 0.02 * shine,
                                 green: 0.78 + 0.15 * shine,
                                 blue: 0.40 + 0.30 * shine)
            for (x, y, shade) in Self.crescent {
                let pixel = CGRect(x: center.x + Double(x) * unit,
                                   y: center.y + Double(y) * unit, width: unit, height: unit)
                let intensity = (0.085 + 0.915 * level) * shade
                context.fill(Path(pixel), with: .color(moonGold.opacity(intensity)))
            }

            let stars = [(-28, -7), (-19, 11), (-13, -11), (13, -9), (18, 5), (25, -4), (30, 10), (7, 12)]
            for (index, star) in stars.enumerated() {
                let (x, y) = star
                let shimmer = 0.12 * (1 + sin(time * 1.45 + Double(index) * 1.7)) / 2
                let rect = CGRect(x: center.x + Double(x) * unit, y: center.y + Double(y) * unit,
                                  width: x == 18 ? 6 : 3, height: x == 18 ? 6 : 3)
                context.fill(Path(rect), with: .color(skyGold.opacity((x == 18 ? 0.44 : 0.21) + shimmer)))
            }
            if time != 0 { drawVisitors(in: context, size: size, time: time) }
        }
    }

    private func drawClouds(in context: GraphicsContext, size: CGSize, time: TimeInterval) {
        let near = (time + 6).truncatingRemainder(dividingBy: 29) / 29
        let far = (time + 20).truncatingRemainder(dividingBy: 42) / 42
        let lilac = Color(red: 0.46, green: 0.43, blue: 0.61)
        drawSprite(Self.cloud, colors: ["1": lilac.opacity(0.12), "2": lilac.opacity(0.20)],
                   x: -52 + near * (size.width + 52), y: 23, unit: 3, in: context)
        drawSprite(Self.cloud, colors: ["1": lilac.opacity(0.09), "2": lilac.opacity(0.15)],
                   x: size.width - far * (size.width + 76), y: size.height - 32, unit: 4, in: context)
    }

    private func drawVisitors(in context: GraphicsContext, size: CGSize, time: TimeInterval) {
        let birdProgress = (time + 12).truncatingRemainder(dividingBy: 23) / 23
        drawSprite(Self.bird, colors: ["x": Color(red: 0.76, green: 0.68, blue: 0.72).opacity(0.65)],
                   x: size.width + 8 - birdProgress * (size.width + 35),
                   y: 26 + 5 * sin(birdProgress * 13), unit: 2, in: context)
        let starProgress = (time + 7).truncatingRemainder(dividingBy: 18) / 18
        drawSprite(Self.star, colors: ["x": Color(red: 0.98, green: 0.78, blue: 0.40).opacity(0.65)],
                   x: -12 + starProgress * (size.width + 24),
                   y: size.height - 48 + 7 * sin(starProgress * 12), unit: 1.5, in: context)
        let phase = time.truncatingRemainder(dividingBy: 34)
        if (3...9).contains(phase) {
            let progress = (phase - 3) / 6
            let cloak = Color(red: 0.34, green: 0.28, blue: 0.47)
            drawSprite(Self.rider, colors: ["x": cloak, "c": skyGold.opacity(0.38),
                                           "b": skyGold.opacity(0.33), "f": skyGold.opacity(0.49)],
                       x: -39 + progress * (size.width + 39),
                       y: size.height - 24 + 3 * sin(progress * 14), unit: 2, in: context)
        } else if (16...23).contains(phase) {
            let progress = (phase - 16) / 7
            let red = Color(red: 0.63, green: 0.19, blue: 0.32)
            drawSprite(Self.balloon, colors: ["r": red.opacity(0.79), "d": red.opacity(0.61),
                                             "h": Color(red: 0.83, green: 0.38, blue: 0.45),
                                             "s": skyGold.opacity(0.3)],
                       x: size.width * (0.80 + progress * 0.14) + 3 * sin(progress * 11),
                       y: size.height - 9 - progress * (size.height + 25), unit: 2, in: context)
        } else if (27...28.2).contains(phase) {
            let progress = (phase - 27) / 1.2
            let x = size.width * (0.56 + 0.38 * progress)
            let y = 13 + 34 * progress
            let fade = min(1, min(progress, 1 - progress) * 10)
            for pixel in 0..<6 {
                let tail = Double(pixel)
                let rect = CGRect(x: (x - tail * 4).rounded(), y: (y - tail).rounded(),
                                  width: pixel == 0 ? 4 : 3, height: pixel == 0 ? 3 : 2)
                context.fill(Path(rect), with: .color(skyGold.opacity(fade * (0.72 - tail * 0.11))))
            }
        }
    }

    private func drawSprite(_ rows: [String], colors: [Character: Color],
                            x: Double, y: Double, unit: Double, in context: GraphicsContext) {
        for (row, line) in rows.enumerated() {
            for (column, pixel) in line.enumerated() {
                guard let color = colors[pixel] else { continue }
                let rect = CGRect(x: x.rounded() + Double(column) * unit,
                                  y: y.rounded() + Double(row) * unit, width: unit, height: unit)
                context.fill(Path(rect), with: .color(color))
            }
        }
    }
}

enum InterfaceScale: Int, CaseIterable, Identifiable {
    case compact = 85
    case standard = 100
    case large = 115
    case extraLarge = 130

    var id: Self { self }
    var factor: CGFloat { CGFloat(rawValue) / 100 }
}

private struct AppearancePicker: View, Equatable {
    @AppStorage("InterfaceAppearance") private var appearance = "System"

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { true }

    var body: some View {
        HStack {
            Text("Appearance").font(.subheadline)
            Spacer(minLength: 8)
            Picker("Appearance", selection: $appearance) {
                Text("System").tag("System")
                Text("Light").tag("Light")
                Text("Dark").tag("Dark")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 190)
        }
    }
}

private struct InterfaceScalePicker: View, Equatable {
    @Binding var selection: InterfaceScale
    let current: InterfaceScale

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.current == rhs.current
    }

    var body: some View {
        HStack {
            Text("Interface size").font(.subheadline)
            Spacer(minLength: 8)
            Picker("Interface size", selection: $selection) {
                ForEach(InterfaceScale.allCases) { scale in
                    Text("\(scale.rawValue)%").tag(scale)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 190)
        }
        .frame(maxWidth: .infinity)
    }
}

struct MainView: View {
    static let width: CGFloat = 390
    @ObservedObject var model: LogoModel
    @Binding var interfaceScale: InterfaceScale
    let logicalWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(productName).font(.system(size: 26, weight: .medium, design: .serif))
                    HStack(spacing: 8) {
                        Text(productByline).foregroundStyle(gold.opacity(0.75))
                        if let appVersion {
                            Text("v\(appVersion)")
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("Version \(appVersion)")
                        }
                    }
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                }
                Spacer()
                Text(model.available
                     ? (model.outputSuspended ? (model.recoveringOutput ? "RECONNECTING" : "LOGO PAUSED")
                        : (model.enabled ? "LOGO ENABLED" : "LOGO OFF"))
                     : "UNAVAILABLE")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(gold)
            }

            PixelMoon(level: model.level)
                .frame(height: 145)
                .background { AppearanceBackground(sky: true).clipShape(RoundedRectangle(cornerRadius: 12)) }
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(gold.opacity(0.22)))
                .animation(.linear(duration: 0.035), value: model.level)

            HStack(spacing: 7) {
                Circle()
                    .fill(model.outputSuspended ? Color.orange : gold.opacity(0.5 + model.level * 0.5))
                    .frame(width: 6, height: 6)
                Text("LIVE OUTPUT")
                    .tracking(1.1)
                Spacer()
                Text(model.level.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(model.outputSuspended ? Color.orange : gold.opacity(0.78))
            .padding(.horizontal, 3)

            VStack(alignment: .leading, spacing: 9) {
                Toggle(model.logoControlAllowed ? "Logo illumination" : "Control logo light",
                       isOn: Binding(get: { model.enabled }, set: model.setEnabled))
                    .toggleStyle(.switch)
                    .tint(gold)
                    .disabled(!model.available)
                if !model.logoControlAllowed {
                    controlDescription("Off by default; macOS controls the logo.")
                }
                if model.enabled {
                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Clamshell", isOn: Binding(get: { model.clamshellEnabled }, set: model.setClamshellEnabled))
                            .toggleStyle(.switch)
                            .tint(gold)
                        controlDescription(clamshellDescription)
                    }
                    .padding(.leading, 12)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(gold.opacity(0.30)).frame(width: 1)
                    }
                    .padding(.leading, 7)
                    .disabled(!model.available || !model.effectsAvailable)
                }
            }
            .padding(11)
            .background(gold.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(gold.opacity(0.15)))

            VStack(alignment: .leading, spacing: 9) {
                BrightnessModePicker(model: model, mode: model.brightnessMode)
                    .equatable()
                if model.brightnessMode == .manual {
                    Text(model.effect == .steady ? "Brightness" : "Peak brightness")
                        .font(.subheadline)
                    ManualBrightnessSlider(model: model, label: model.effect == .steady ? "Brightness" : "Peak brightness")
                        .frame(height: 22)
                    controlDescription(model.effect == .steady
                        ? "Sets brightness independently of the screen. Use Logo illumination to turn the light fully off."
                        : "Sets the brightest level this effect can reach.")
                }
            }
            .disabled(!model.enabled || !model.effectsAvailable)

            VStack(alignment: .leading, spacing: 9) {
                Text("Effect").font(.subheadline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                    ForEach(Effect.allCases) { effect in
                        Button {
                            model.choose(effect)
                        } label: {
                            Label(effect.rawValue, systemImage: effect.icon)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(gold.opacity(model.effect == effect ? 0.19 : 0.04),
                                            in: RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7)
                                    .strokeBorder(gold.opacity(model.effect == effect ? 0.65 : 0.16)))
                                .foregroundStyle(model.effect == effect ? gold : Color.primary)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(model.effect == effect ? .isSelected : [])
                        .accessibilityHint(effect.description)
                    }
                }
                .disabled(!model.enabled || !model.effectsAvailable)
                controlDescription(model.effect.description)
            }

            if model.effect == .pulse {
                VStack(alignment: .leading, spacing: 2) {
                    percentageSlider("Pulse depth",
                                     value: Binding(get: { model.pulseDepth }, set: model.setPulseDepth),
                                     range: 0.15...0.70)
                    if model.brightnessMode == .manual {
                        controlDescription("How far the logo dims during each pulse.")
                    }
                }
                .disabled(!model.enabled || !model.effectsAvailable)
            }

            if model.effect == .typing {
                typingControls
            }

            if model.effect == .breathe || model.effect == .pulse {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Speed").font(.subheadline)
                        Slider(value: Binding(get: { model.speed }, set: model.setSpeed), in: model.speedRange)
                            .accessibilityLabel("Effect speed").tint(gold)
                        Text(model.speed.formatted(.number.precision(.fractionLength(1))) + "×")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                    if model.brightnessMode == .manual {
                        controlDescription(model.effect == .breathe
                            ? "How quickly the logo repeats the fade."
                            : "How often the logo pulses.")
                    }
                    if model.effect == .pulse {
                        Label("Rapid flashing above 3×", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(gold.opacity(model.fastPulse ? 1 : 0.62))
                    }
                }
                .disabled(!model.enabled || !model.effectsAvailable)
            }

            ReactiveLightControls(model: model, showsDetails: true)

            DisclosureGroup("Privacy & permissions") {
                VStack(alignment: .leading, spacing: 8) {
                    controlDescription("Typing uses Input Monitoring across apps and counts presses, not text. Music uses System Audio Recording; Microphone uses microphone access. Audio is measured live and recordings are not saved.")
                    controlDescription("Notification flashes use Accessibility to detect banner structure, not message text. Accessibility grants broader control of your Mac than this feature uses.")
                    controlDescription("These permissions are optional. Turn features off to stop monitoring, or revoke access in System Settings → Privacy & Security.")
                }
                .padding(.top, 6)
            }
            .font(.caption)
            .tint(gold)

            if let status {
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.outputSuspended {
                Button("Retry logo control", action: model.retryOutput)
                    .tint(gold)
                    .disabled(!model.enabled || model.recoveringOutput)
            }

            VStack(alignment: .leading, spacing: 8) {
                AppearancePicker().equatable()
                InterfaceScalePicker(selection: $interfaceScale, current: interfaceScale)
                    .equatable()
                Toggle("Keep in menu bar", isOn: Binding(get: { model.showInMenuBar }, set: model.setShowInMenuBar))
                LoginItemControl(model: model)
            }
            .toggleStyle(.switch)
            .tint(gold)
        }
        .padding(25)
        .frame(width: logicalWidth)
        .foregroundStyle(.primary)
        .background { AppearanceBackground() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.open()
        }
    }

    private var clamshellDescription: String {
        if model.clamshellEnabled {
            switch model.clamshellPower {
            case .holding, .poweredExternalDisplay:
                return "Keeping this Mac awake on power so the effect can run with the lid closed."
            case .externalDisplay:
                return "Keeps the effect running with the lid closed while the external display is awake."
            case .battery:
                return "Plug in to run the effect with the lid closed without an external display."
            case .unavailable:
                return "Closed-lid power control is unavailable. An awake external display can still run the effect."
            case nil:
                break
            }
        }
        return "Runs the selected effect with the lid closed, on power or with an awake external display."
    }

    private var status: String? {
        if let error = model.error { return error }
        if !model.available { return "\(productName) requires a compatible MacBook Pro with an illuminated lid logo." }
        if !model.effectsAvailable { return "Brightness controls are unavailable on this macOS configuration." }
        if model.preparingManual { return "Preparing logo brightness…" }
        if model.brightnessMode == .automatic { return "The logo follows screen brightness and ambient light." }
        if model.brightnessMode == .battery {
            guard let charge = model.batteryLevel else { return "Battery level unavailable. Following screen brightness." }
            return model.effect == .steady
                ? "Logo brightness follows battery charge (\(charge.formatted(.percent)))."
                : "Peak brightness follows battery charge (\(charge.formatted(.percent)))."
        }
        return nil
    }

    private var typingControls: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Active keys").font(.subheadline)
                Text(model.activeKeys.formatted())
                    .font(.system(.subheadline, design: .monospaced))
                    .foregroundStyle(gold)
                    .accessibilityLabel("\(model.activeKeys) active keys")
                Spacer()
                Button("Test key", action: model.testKey)
                    .disabled(model.outputSuspended)
            }
            typingSlider("Key countdown", value: Binding(get: { model.keyLifetime }, set: model.setKeyLifetime),
                         range: TypingLimits.countdown, step: 1, display: "\(Int(model.keyLifetime)) s",
                         description: "How long each keystroke stays active.")
            typingSlider("Keys to peak", value: Binding(get: { Double(model.keysToPeak) },
                                                        set: { model.setKeysToPeak(Int($0.rounded())) }),
                         range: Double(TypingLimits.keysToPeak.lowerBound)...Double(TypingLimits.keysToPeak.upperBound),
                         step: 1, display: "\(model.keysToPeak)",
                         description: "Active keys needed to reach peak brightness.")
            typingSlider("Fade response", value: Binding(get: { model.typingResponse }, set: model.setTypingResponse),
                         range: TypingLimits.response, step: 0.05,
                         display: model.typingResponse.formatted(.number.precision(.fractionLength(2))) + " s",
                         description: "Higher values make brightness changes more gradual.")
            HStack {
                Text(model.typingAcrossApps ? "Counting keys across apps" : "Counting keys in this app")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(model.typingAcrossApps ? "Reconnect" : "Enable across apps",
                       action: model.enableTypingAcrossApps)
            }
            .font(.caption)
            if !model.typingAcrossApps {
                controlDescription("Allow the app in Privacy & Security → Input Monitoring, then reopen it. Counts presses, not text.")
            }
        }
        .tint(gold)
        .padding(12)
        .background(gold.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(gold.opacity(0.17)))
        .disabled(!model.enabled || !model.effectsAvailable)
    }

    private func typingSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                              step: Double, display: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline)
                Slider(value: value, in: range, step: step)
                    .accessibilityLabel(title)
                    .accessibilityValue(display)
                    .accessibilityHint(description)
                    .help(description)
                Text(display)
                    .monospacedDigit()
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }

    private func controlDescription(_ description: String) -> some View {
        Text(description)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func percentageSlider(_ title: String, value: Binding<Double>,
                                  range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Slider(value: value, in: range, step: 0.01)
                .accessibilityLabel(title)
                .accessibilityValue(value.wrappedValue.formatted(.percent))
                .tint(gold)
            Text(value.wrappedValue.formatted(.percent))
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
    }

}

private struct LoginItemControl: View {
    @StateObject private var presentation: MenuPresentation
    private var model: LogoModel { presentation.model }

    init(model: LogoModel) {
        _presentation = StateObject(wrappedValue: MenuPresentation(model: model))
    }

    var body: some View {
        Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
        if model.loginItemStatus == .requiresApproval || model.loginItemError != nil {
            Text(model.loginItemError ?? "Allow \(productName) in Login Items.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Open Login Items", action: SMAppService.openSystemSettingsLoginItems)
                .font(.caption)
        }
    }
}

private struct ReactiveLightControls: View {
    @StateObject private var presentation: MenuPresentation
    private var model: LogoModel { presentation.model }
    let showsDetails: Bool

    init(model: LogoModel, showsDetails: Bool = false) {
        _presentation = StateObject(wrappedValue: MenuPresentation(model: model))
        self.showsDetails = showsDetails
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Toggle("Flash for notifications", isOn: Binding(
                get: { model.notificationFlashes }, set: model.setNotificationFlashes))
            HStack(spacing: 8) {
                Picker("Notification flash count", selection: Binding(
                    get: { model.notificationFlashCount }, set: model.setNotificationFlashCount)) {
                    ForEach(NotificationFlashCount.allCases) { count in
                        Text("\(count.rawValue) flashes").tag(count)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 154)
                Spacer(minLength: 0)
                Button("Test flash", action: model.testNotificationFlash)
            }
            .font(.caption)
            if model.notificationFlashes && !model.notificationAccess {
                Button("Allow banner access", action: model.requestNotificationAccess)
                .font(.caption)
            }
            Toggle("React to microphone", isOn: Binding(
                get: { model.reactToMicrophone }, set: model.setReactToMicrophone))
                .help("Uses the default microphone only while another app is using it.")
            if model.reactToMicrophone {
                microphoneDetails
            }
            VStack(alignment: .leading, spacing: 11) {
                Toggle("Music", isOn: Binding(
                    get: { model.reactToMusic }, set: model.setReactToMusic))
                    .help("Listens to Mac playback only while this switch is on. No audio is saved.")
                if model.reactToMusic {
                    musicDetails
                }
            }
            .padding(12)
            .background(gold.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(gold.opacity(0.17)))
        }
        .toggleStyle(.switch)
        .tint(gold)
        .disabled(!model.enabled || !model.effectsAvailable)
    }

    @ViewBuilder private var microphoneDetails: some View {
        switch model.microphoneStatus {
        case .listening:
            if showsDetails {
                Label("Microphone active · Live volume only", systemImage: "mic.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .waitingForUse:
            if showsDetails {
                Label("Mic off · Waiting for another app", systemImage: "mic.slash")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .permissionRequired:
            Button("Open microphone settings", action: model.openMicrophoneSettings)
                .font(.caption)
        case .unavailable:
            Button("Retry microphone", action: model.refreshReactiveInputs)
                .font(.caption)
        case .requesting, .paused:
            EmptyView()
        }
    }

    @ViewBuilder private var musicDetails: some View {
        if model.musicStatus == .unavailable {
            HStack {
                Text("Check System Audio Recording access in Privacy & Security.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Retry", action: model.retryMusic).font(.caption)
            }
        } else {
            if showsDetails && model.musicStatus == .connecting {
                Text("Connecting to Mac playback…")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Picker("Music response", selection: Binding(
                get: { model.musicStyle }, set: model.setMusicStyle)) {
                    ForEach(MusicStyle.allCases) { style in Text(style.rawValue).tag(style) }
                }
                .pickerStyle(.segmented)
            Picker("Detection", selection: Binding(
                get: { model.musicControlMode }, set: model.setMusicControlMode)) {
                    ForEach(MusicControlMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
            if model.musicControlMode == .manual {
                Picker("Music type", selection: Binding(
                    get: { model.musicPreset }, set: model.setMusicPreset)) {
                    ForEach(MusicPreset.allCases.filter { $0 != .automatic }) { profile in
                        Text(profile.rawValue).tag(profile)
                    }
                }
                .pickerStyle(.menu)
                .font(.caption)
                if showsDetails {
                    Text(model.musicPreset.detail)
                        .font(.caption).foregroundStyle(.secondary)
                }
                musicSlider("Gain", value: Binding(
                    get: { model.musicSensitivity }, set: model.setMusicSensitivity), range: 0.5...2)
                musicSlider("Flash depth", value: Binding(
                    get: { model.musicBeatEmphasis }, set: model.setMusicBeatEmphasis), range: 0...1)
                if model.musicStyle == .lead {
                    musicSlider("Lead sensitivity", value: Binding(
                        get: { model.leadSensitivity }, set: model.setLeadSensitivity), range: 0.5...2)
                }
                if model.musicStyle == .beat {
                    musicSlider("Flash rate", value: Binding(
                        get: { model.musicFlashRate }, set: model.setMusicFlashRate), range: 1...8)
                }
                musicSlider("Drop impact", value: Binding(
                    get: { model.musicDropImpact }, set: model.setMusicDropImpact), range: 0...1)
            }
        }
    }

    private func musicSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        MusicSliderView(title: title, value: value, range: range)
            .frame(height: 22)
    }
}

private struct MusicSliderView: NSViewRepresentable {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    @Environment(\.isEnabled) private var isEnabled

    final class TrackingSlider: NSSlider {
        private(set) var isTracking = false
        var onTrackingEnd: (() -> Void)?

        override func mouseDown(with event: NSEvent) {
            isTracking = true
            defer { isTracking = false; onTrackingEnd?() }
            super.mouseDown(with: event)
        }
    }

    @MainActor final class Coordinator: NSObject {
        let slider = TrackingSlider()
        let label = NSTextField(labelWithString: "")
        let readout = NSTextField(labelWithString: "")
        var binding: Binding<Double>

        init(binding: Binding<Double>) {
            self.binding = binding
            super.init()
        }

        @objc func changed(_ sender: NSSlider) {
            let next = (sender.doubleValue * 20).rounded() / 20
            guard next != binding.wrappedValue else { return }
            binding.wrappedValue = next
            readout.stringValue = next.formatted(.number.precision(.fractionLength(2)))
        }

        func sync() {
            guard !slider.isTracking else { return }
            let current = binding.wrappedValue
            if abs(slider.doubleValue - current) > 0.001 { slider.doubleValue = current }
            let text = current.formatted(.number.precision(.fractionLength(2)))
            if readout.stringValue != text { readout.stringValue = text }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(binding: $value) }

    func makeNSView(context: Context) -> NSView {
        let row = NSView()
        let owner = context.coordinator
        owner.label.stringValue = title
        owner.label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        owner.readout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        owner.readout.alignment = .right
        owner.slider.minValue = range.lowerBound
        owner.slider.maxValue = range.upperBound
        owner.slider.isContinuous = true
        owner.slider.trackFillColor = NSColor(gold)
        owner.slider.setAccessibilityLabel(title)
        owner.slider.target = owner
        owner.slider.action = #selector(Coordinator.changed(_:))
        owner.slider.onTrackingEnd = { [weak owner] in owner?.sync() }
        for view in [owner.label, owner.slider, owner.readout] {
            view.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(view)
        }
        NSLayoutConstraint.activate([
            owner.label.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            owner.label.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            owner.label.widthAnchor.constraint(equalToConstant: 110),
            owner.slider.leadingAnchor.constraint(equalTo: owner.label.trailingAnchor, constant: 8),
            owner.slider.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            owner.readout.leadingAnchor.constraint(equalTo: owner.slider.trailingAnchor, constant: 8),
            owner.readout.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            owner.readout.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            owner.readout.widthAnchor.constraint(equalToConstant: 34),
        ])
        owner.sync()
        return row
    }

    func updateNSView(_ row: NSView, context: Context) {
        let owner = context.coordinator
        owner.binding = $value
        owner.slider.isEnabled = isEnabled
        owner.sync()
    }
}

private struct BrightnessModePicker: View, Equatable {
    let model: LogoModel
    let mode: BrightnessMode

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.mode == rhs.mode
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("Logo brightness")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 0)
            Picker("Logo brightness", selection: Binding(get: { mode }, set: model.setBrightnessMode)) {
                ForEach(BrightnessMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 172)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ManualBrightnessSlider: NSViewRepresentable {
    let model: LogoModel
    let label: String
    @Environment(\.isEnabled) private var isEnabled

    final class TrackingSlider: NSSlider {
        private(set) var isTracking = false
        var onTrackingEnd: (() -> Void)?

        override func mouseDown(with event: NSEvent) {
            isTracking = true
            defer {
                isTracking = false
                onTrackingEnd?()
            }
            super.mouseDown(with: event)
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        let slider = TrackingSlider()
        let readout = NSTextField(labelWithString: "")
        var value: Double
        private let onChange: (Double) -> Void
        private var brightnessObservation: AnyCancellable?

        init(model: LogoModel) {
            value = model.brightness
            onChange = { [weak model] in model?.setBrightness($0) }
            super.init()
            brightnessObservation = model.$brightness.removeDuplicates().dropFirst().sink { [weak self] value in
                guard let self, !self.slider.isTracking else { return }
                self.value = value
                self.updateReadout()
                self.syncSlider()
            }
        }

        @objc func sliderChanged(_ sender: NSSlider) {
            let next = sender.doubleValue.rounded() / 100
            guard next != value else { return }
            value = next
            updateReadout()
            onChange(next)
        }

        func updateReadout() {
            let text = value.formatted(.percent)
            if readout.stringValue != text {
                readout.stringValue = text
                slider.setAccessibilityValueDescription(text)
            }
        }

        func syncSlider() {
            if !slider.isTracking, abs(slider.doubleValue - value * 100) > 0.001 {
                slider.doubleValue = value * 100
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSView {
        let row = NSView()
        let owner = context.coordinator
        let slider = owner.slider
        slider.minValue = 0
        slider.maxValue = 100
        slider.isContinuous = true
        slider.trackFillColor = NSColor(gold)
        slider.target = owner
        slider.action = #selector(Coordinator.sliderChanged(_:))
        slider.onTrackingEnd = { [weak owner] in owner?.syncSlider() }
        owner.syncSlider()

        let readout = owner.readout
        readout.alignment = .right
        readout.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        readout.lineBreakMode = .byClipping
        readout.setAccessibilityElement(false)
        owner.updateReadout()

        slider.translatesAutoresizingMaskIntoConstraints = false
        readout.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(slider)
        row.addSubview(readout)
        NSLayoutConstraint.activate([
            slider.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            slider.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            readout.leadingAnchor.constraint(equalTo: slider.trailingAnchor, constant: 9),
            readout.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            readout.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            readout.widthAnchor.constraint(equalToConstant: 39),
        ])
        return row
    }

    func updateNSView(_ row: NSView, context: Context) {
        let owner = context.coordinator
        if owner.slider.isEnabled != isEnabled { owner.slider.isEnabled = isEnabled }
        if owner.slider.accessibilityLabel() != label { owner.slider.setAccessibilityLabel(label) }
    }
}

@MainActor
private final class MenuPresentation: ObservableObject {
    let model: LogoModel
    private var observation: AnyCancellable?

    init(model: LogoModel) {
        self.model = model
        observation = Publishers.MergeMany([
            changes(model.$enabled), changes(model.$logoControlAllowed), changes(model.$brightnessMode), changes(model.$effect),
            changes(model.$clamshellEnabled), changes(model.$loginItemStatus), changes(model.$loginItemError),
            changes(model.$notificationFlashes), changes(model.$notificationAccess),
            changes(model.$notificationFlashCount),
            changes(model.$reactToMicrophone), changes(model.$microphoneStatus),
            changes(model.$reactToMusic), changes(model.$musicStatus),
            changes(model.$musicSensitivity), changes(model.$leadSensitivity), changes(model.$musicBeatEmphasis),
            changes(model.$musicFlashRate), changes(model.$musicDropImpact),
            changes(model.$musicPreset), changes(model.$musicStyle),
            changes(model.$musicControlMode),
            changes(model.$outputSuspended), changes(model.$error),
        ])
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in self?.objectWillChange.send() }
    }

    private func changes<Value: Equatable>(_ publisher: Published<Value>.Publisher) -> AnyPublisher<Void, Never> {
        publisher.removeDuplicates().dropFirst().map { _ in () }.eraseToAnyPublisher()
    }
}

private struct LidMenu: View {
    static let width: CGFloat = 312
    @AppStorage("InterfaceAppearance") private var appearance = "System"
    @ObservedObject var presentation: MenuPresentation
    let onHeightChange: (CGFloat) -> Void
    let openControls: () -> Void
    private var model: LogoModel { presentation.model }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(gold)
                    .frame(width: 35, height: 35)
                    .background(gold.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(productName).font(.system(size: 21, weight: .medium, design: .serif))
                    Text(productByline).font(.caption).foregroundStyle(.secondary)
                    if let appVersion {
                        Text("v\(appVersion)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Version \(appVersion)")
                    }
                }
                Spacer()
                Button(action: openControls) { Image(systemName: "slider.horizontal.3") }
                    .buttonStyle(.borderless)
                    .help("Open controls")
                    .accessibilityLabel("Open controls")
            }
            Divider()
            Toggle(model.logoControlAllowed ? "Logo illumination" : "Control logo light",
                   isOn: Binding(get: { model.enabled }, set: model.setEnabled))
                .disabled(!model.available)
            if !model.logoControlAllowed {
                Text("Off by default · macOS controls the logo")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 7) {
                BrightnessModePicker(model: model, mode: model.brightnessMode)
                    .equatable()
                if model.brightnessMode == .manual {
                    ManualBrightnessSlider(model: model, label: model.effect == .steady ? "Brightness" : "Peak brightness")
                        .frame(width: Self.width - 32, height: 22)
                }
            }
            .disabled(!model.enabled || !model.effectsAvailable)
            VStack(alignment: .leading, spacing: 6) {
                Text("Effect")
                    .font(.subheadline.weight(.medium))
                    .accessibilityHidden(true)
                Picker("Effect", selection: Binding(get: { model.effect }, set: model.choose)) {
                    ForEach(Effect.allCases) { effect in Text(effect.rawValue).tag(effect) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.regular)
                .frame(maxWidth: .infinity)
            }
            .disabled(!model.enabled || !model.effectsAvailable)
            Toggle("Clamshell", isOn: Binding(get: { model.clamshellEnabled }, set: model.setClamshellEnabled))
                .disabled(!model.enabled || !model.effectsAvailable)
            if model.outputSuspended {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text(model.recoveringOutput ? "Reconnecting to logo…" : "Logo control paused")
                    Spacer(minLength: 0)
                    if !model.recoveringOutput {
                        Button("Retry", action: model.retryOutput)
                    }
                }
                .font(.caption)
                .foregroundStyle(gold)
            }
            Divider()
            ReactiveLightControls(model: model)
            Divider()
            LoginItemControl(model: model)
            HStack {
                Button("Hide from menu bar") {
                    openControls()
                    model.hideMenuBarWhenControlsOpen()
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .font(.caption)
        }
        .toggleStyle(.switch)
        .tint(gold)
        .padding(16)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background { AppearanceBackground() }
        .preferredColorScheme(interfaceColorScheme(appearance))
        .animation(.easeInOut(duration: 0.35), value: appearance)
        .transaction { $0.disablesAnimations = true }
        .onAppear {
            model.refreshLoginItem()
            model.refreshReactiveInputs()
        }
        .onGeometryChange(for: CGFloat.self) { geometry in
            ceil(geometry.size.height)
        } action: { height in
            onHeightChange(height)
        }
    }

}

@MainActor
private final class LidApplicationDelegate: NSObject, NSApplicationDelegate {
    private var menuPreference: AnyCancellable?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var openControls: (() -> Void)?

    func connect(model: LogoModel, openControls: @escaping () -> Void) {
        self.openControls = openControls
        guard menuPreference == nil else { return }
        menuPreference = model.$showInMenuBar.removeDuplicates().sink { [weak self, weak model] visible in
            guard let model else { return }
            self?.setMenuBarVisible(visible, model: model)
        }
    }

    private func setMenuBarVisible(_ visible: Bool, model: LogoModel) {
        if !visible {
            popover?.close()
            popover = nil
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let panel = NSPopover()
        panel.behavior = .transient
        panel.appearance = NSAppearance(named: .darkAqua)
        let menu = LidMenu(presentation: MenuPresentation(model: model), onHeightChange: { [weak panel] height in
            // AppKit should resize only when a section appears or disappears.
            // Slider values keep the same layout and leave the anchor alone.
            DispatchQueue.main.async {
                guard let panel, height > 0, panel.contentSize.height != height else { return }
                panel.contentSize = NSSize(width: LidMenu.width, height: height)
            }
        }) { [weak self] in
            self?.popover?.close()
            self?.openControls?()
        }
        let host = NSHostingController(rootView: menu)
        host.sizingOptions = []
        let ideal = host.sizeThatFits(in: CGSize(width: LidMenu.width, height: .greatestFiniteMagnitude))
        panel.contentSize = NSSize(width: LidMenu.width, height: ceil(ideal.height))
        panel.contentViewController = host
        popover = panel

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(systemSymbolName: "moon.stars", accessibilityDescription: productName)
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.toolTip = productName
        item.button?.target = self
        item.button?.action = #selector(togglePopover(_:))
        statusItem = item
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard sender === statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.close()
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: "ShowInMenuBar")
    }
}

private final class ControlsWindowSize: ObservableObject {
    @Published var contentHeight: CGFloat = 640
    @Published var windowWidth: CGFloat = MainView.width
    @Published var availableWidth: CGFloat = 900
    @Published var availableHeight: CGFloat = 740
    var configuredWindow = false
}

private struct ControlsWindow: View {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("InterfaceAppearance") private var appearance = "System"
    @AppStorage("InterfaceScale") private var interfaceScale = InterfaceScale.standard
    @AppStorage("ControlsWindowWidth") private var preferredWindowWidth = Double(MainView.width)
    @AppStorage("ControlsWindowHeight") private var preferredWindowHeight = 620.0
    @StateObject private var size = ControlsWindowSize()
    let model: LogoModel
    let appDelegate: LidApplicationDelegate

    var body: some View {
        let factor = interfaceScale.factor
        let minimumWidth = min(MainView.width * factor, size.availableWidth)
        let width = size.configuredWindow ? size.windowWidth : minimumWidth
        let height = size.contentHeight * factor
        let minimumHeight = min(360 * factor, size.availableHeight)
        let preferredHeight = min(height, size.availableHeight, 620 * factor)
        ScrollView {
            MainView(model: model, interfaceScale: $interfaceScale, logicalWidth: width / factor)
                .fixedSize(horizontal: true, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: { ceil($0.size.height) }) { height in
                    if height > 0, height != size.contentHeight { size.contentHeight = height }
                }
                // The transform changes drawing size, so reserve the corresponding scroll area.
                .scaleEffect(factor, anchor: .topLeading)
                .frame(width: width, height: height, alignment: .topLeading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(minWidth: minimumWidth, idealWidth: width, maxWidth: size.availableWidth,
               minHeight: minimumHeight, idealHeight: preferredHeight, maxHeight: size.availableHeight)
        .background { AppearanceBackground() }
        .preferredColorScheme(interfaceColorScheme(appearance))
        .animation(.easeInOut(duration: 0.35), value: appearance)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.title == productName else { return }
            updateAvailableHeight(window.screen)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) { notification in
            guard size.configuredWindow, let window = notification.object as? NSWindow,
                  window.title == productName else { return }
            size.windowWidth = window.contentLayoutRect.width
            preferredWindowWidth = Double(size.windowWidth / factor)
            preferredWindowHeight = Double(window.contentLayoutRect.height / factor)
            keepWindowVisible(window)
        }
        .onChange(of: interfaceScale) { _, newScale in
            DispatchQueue.main.async {
                guard let window = NSApp.windows.first(where: { $0.title == productName }) else { return }
                size.configuredWindow = false
                let newFactor = newScale.factor
                let newWidth = min(max(CGFloat(preferredWindowWidth) * newFactor,
                                       MainView.width * newFactor), size.availableWidth)
                let newHeight = min(max(CGFloat(preferredWindowHeight) * newFactor,
                                        360 * newFactor), size.availableHeight)
                window.setContentSize(NSSize(width: newWidth, height: newHeight))
                size.windowWidth = newWidth
                size.configuredWindow = true
                keepWindowVisible(window)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            updateAvailableHeight()
        }
        .onAppear {
            updateAvailableHeight()
            DispatchQueue.main.async {
                guard !size.configuredWindow,
                      let window = NSApp.windows.first(where: { $0.title == productName }) else { return }
                let savedWidth = min(max(CGFloat(preferredWindowWidth) * factor,
                                         minimumWidth), size.availableWidth)
                let savedHeight = min(max(CGFloat(preferredWindowHeight) * factor,
                                          minimumHeight), size.availableHeight)
                window.setContentSize(NSSize(width: savedWidth, height: savedHeight))
                size.windowWidth = savedWidth
                size.configuredWindow = true
                keepWindowVisible(window)
            }
            let showWindow = openWindow
            appDelegate.connect(model: model) {
                if NSApp.activationPolicy() == .accessory {
                    NSApp.setActivationPolicy(.regular)
                }
                showWindow(id: "main", value: "controls")
                NSApp.activate(ignoringOtherApps: true)
            }
            model.open()
        }
    }

    private func updateAvailableHeight(_ screen: NSScreen? = nil) {
        let windowScreen = screen ?? NSApp.windows.first { $0.title == productName }?.screen ?? NSScreen.main
        if let windowScreen {
            size.availableWidth = max(300, windowScreen.visibleFrame.width - 24)
            size.availableHeight = max(240, windowScreen.visibleFrame.height - 56)
        }
    }

    private func keepWindowVisible(_ window: NSWindow) {
        guard let screen = window.screen else { return }
        let safe = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let frame = window.frame
        let origin = NSPoint(
            x: max(safe.minX, min(frame.minX, safe.maxX - frame.width)),
            y: max(safe.minY, min(frame.minY, safe.maxY - frame.height)))
        if origin != frame.origin { window.setFrameOrigin(origin) }
    }
}

@main
struct LidLuneApp: App {
    @StateObject private var model = LogoModel()
    @NSApplicationDelegateAdaptor(LidApplicationDelegate.self) private var appDelegate

    init() {
        if CommandLine.arguments.contains("--probe") {
            let hardware = LogoHardware()
            print("Logo mode: \(hardware?.mode.map(String.init) ?? "unavailable")")
            print("Direct logo interface: \(LogoPWM() != nil ? "available" : "unavailable")")
            exit(hardware?.mode == nil ? 1 : 0)
        }
    }

    var body: some Scene {
        WindowGroup(productName, id: "main", for: String.self) { _ in
            ControlsWindow(model: model, appDelegate: appDelegate)
        } defaultValue: {
            "controls"
        }
        .windowResizability(.contentSize)
        .defaultSize(width: MainView.width, height: 620)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
