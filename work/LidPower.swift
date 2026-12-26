import Darwin
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

enum LidPowerHardware {
    static func readLidClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return (IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString,
                                                kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.boolValue
    }

    static var batteryLevel: Double? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let charge = description[kIOPSCurrentCapacityKey] as? Int, charge >= 0,
                  let capacity = description[kIOPSMaxCapacityKey] as? Int, capacity > 0
            else { continue }
            return min(1, Double(charge) / Double(capacity))
        }
        return nil
    }

}

#if LID_POWER_HELPER
@main
final class LidPowerHelper {
    static func main() {
        let restoreGate = CommandLine.arguments.contains("--restore-logo-gate")
        let restoreMapping = CommandLine.arguments.contains("--restore-logo-mapping")
        if restoreGate || restoreMapping || CommandLine.arguments.contains("--restore-logo") {
            var cancel: UInt8 = 0
            var received: Int
            repeat { received = Darwin.read(STDIN_FILENO, &cancel, 1) } while received < 0 && errno == EINTR
            if received != 1 || cancel != 67 {
                if let system = LogoHardware() {
                    if restoreMapping {
                        let defaults = UserDefaults(suiteName: Bundle.main.bundleIdentifier ?? "local.lalunedoree.lid") ?? .standard
                        for attempt in 0..<4 {
                            if system.restoreBrightnessMapping(defaults: defaults) { break }
                            if attempt < 3 { Thread.sleep(forTimeInterval: 0.08) }
                        }
                    } else if restoreGate {
                        system.setLogoFadeDuration(0)
                        if LidPowerHardware.readLidClosed() != false { system.restoreClosedLogoGate() }
                    } else if system.mode == 0 && !CommandLine.arguments.contains("--restore-logo-off") {
                        _ = system.setEnabled(true)
                    }
                }
            }
            return
        }
    }
}
#else
// The only awake mode is an idle-sleep assertion. It never overrides lid sleep.
@MainActor
final class OpenLidAwakeController {
    private var assertion: IOPMAssertionID = 0
    private var timer: DispatchSourceTimer?
    private let onUnavailable: (Bool) -> Void
    private let readLid: () -> Bool?
    private let acquire: () -> IOPMAssertionID?
    private let releaseAssertion: (IOPMAssertionID) -> Void

    init(onUnavailable: @escaping (Bool) -> Void,
         readLid: @escaping () -> Bool? = LidPowerHardware.readLidClosed,
         acquire: @escaping () -> IOPMAssertionID? = {
             var value: IOPMAssertionID = 0
             let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                 IOPMAssertionLevel(kIOPMAssertionLevelOn), "The Logo Thingy: Keep awake" as CFString, &value)
             return result == kIOReturnSuccess ? value : nil
         }, release: @escaping (IOPMAssertionID) -> Void = { IOPMAssertionRelease($0) }) {
        self.onUnavailable = onUnavailable
        self.readLid = readLid
        self.acquire = acquire
        self.releaseAssertion = release
    }

    func setEnabled(_ enabled: Bool) {
        timer?.cancel()
        timer = nil
        guard enabled else { release(); onUnavailable(false); return }
        refresh()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.refresh() }
        self.timer = timer
        timer.resume()
    }

    private func refresh() {
        guard OpenLidAwakePolicy.shouldHold(enabled: true, lidClosed: readLid()) else {
            release()
            onUnavailable(false)
            return
        }
        guard assertion == 0 else { return }
        assertion = acquire() ?? 0
        onUnavailable(assertion == 0)
    }

    private func release() {
        if assertion != 0 { releaseAssertion(assertion); assertion = 0 }
    }

    #if AWAKE_TEST
    func refreshForTesting() { refresh() }
    #endif
}

// Restore the native logo settings if the parent exits without releasing them.
@MainActor
final class LogoPowerRecovery {
    enum Setting: String {
        case logoPower = "--restore-logo"
        case logoGate = "--restore-logo-gate"
        case logoMapping = "--restore-logo-mapping"
    }

    private var input: Pipe?
    private var process: Process?
    private let setting: Setting
    var isActive: Bool { input != nil && process?.isRunning == true }

    #if RECOVERY_TEST
    var executableOverride: URL?
    var processIdentifierForTesting: Int32? { process?.processIdentifier }
    #endif

    init(_ setting: Setting = .logoPower) { self.setting = setting }

    func start(restorePowerOn: Bool = true) -> Bool {
        if input != nil && process?.isRunning != true {
            try? input?.fileHandleForWriting.close()
            input = nil
            process = nil
        }
        #if RECOVERY_TEST
        let executable = executableOverride ?? Bundle.main.url(forAuxiliaryExecutable: "LidPowerHelper")
        #else
        let executable = Bundle.main.url(forAuxiliaryExecutable: "LidPowerHelper")
        #endif
        guard input == nil, let executable else {
            return false
        }
        let task = Process()
        let input = Pipe()
        task.executableURL = executable
        task.arguments = [setting.rawValue] + (setting == .logoPower && !restorePowerOn ? ["--restore-logo-off"] : [])
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        task.standardInput = input
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            self.input = input
            self.process = task
            return true
        } catch {
            return false
        }
    }

    func finish(restore: Bool) {
        guard let input else { return }
        if !restore, process?.isRunning == true {
            try? input.fileHandleForWriting.write(contentsOf: Data([67]))
        }
        try? input.fileHandleForWriting.close()
        self.input = nil
        process = nil
    }
}
#endif
