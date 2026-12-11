import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt

enum LidPowerHardware {
    private static let setClamshellSleepState: UInt32 = 12

    static func readLidClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return (IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString,
                                                kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.boolValue
    }

    static var onACPower: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        return IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == "AC Power"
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

    static var hasExternalDisplay: Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    static func setLidSleepDisabled(_ disabled: Bool) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return false }
        defer { IOServiceClose(connection) }
        var value: UInt64 = disabled ? 1 : 0
        return IOConnectCallScalarMethod(connection, setClamshellSleepState, &value, 1, nil, nil) == KERN_SUCCESS
    }
}

enum LidPowerStatus: UInt8 {
    case holding = 72 // H
    case poweredExternalDisplay = 80 // P
    case externalDisplay = 69 // E
    case battery = 66 // B
    case unavailable = 70 // F

    var keepsMacAwake: Bool { self == .holding || self == .poweredExternalDisplay }
}

#if LID_POWER_HELPER
@main
final class LidPowerHelper {
    private var systemAssertion: IOPMAssertionID = 0
    private var idleAssertion: IOPMAssertionID = 0
    private var ownsLidHold = false
    private var lastStatus: LidPowerStatus?
    private var lastWrite = -Double.infinity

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

        signal(SIGPIPE, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        let helper = LidPowerHelper()
        let parentPipe = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        parentPipe.setEventHandler {
            var byte: UInt8 = 0
            if Darwin.read(STDIN_FILENO, &byte, 1) <= 0 {
                helper.release()
                exit(0)
            }
        }
        parentPipe.resume()

        let terminate = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminate.setEventHandler {
            helper.release()
            exit(0)
        }
        terminate.resume()

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { helper.refresh() }
        timer.schedule(deadline: .now(), repeating: .milliseconds(350), leeway: .milliseconds(50))
        timer.resume()
        withExtendedLifetime((parentPipe, terminate, timer)) { dispatchMain() }
    }

    private func refresh() {
        let external = LidPowerHardware.hasExternalDisplay
        guard LidPowerHardware.onACPower else {
            release(preserveExternalDisplay: external)
            report(external ? .externalDisplay : .battery)
            return
        }

        if systemAssertion == 0 || idleAssertion == 0 {
            let name = "The Logo Thingy Clamshell" as CFString
            guard IOPMAssertionCreateWithName("PreventSystemSleep" as CFString,
                                              IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                              name, &systemAssertion) == kIOReturnSuccess,
                  IOPMAssertionCreateWithName("PreventUserIdleSystemSleep" as CFString,
                                              IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                              name, &idleAssertion) == kIOReturnSuccess
            else {
                release(preserveExternalDisplay: external)
                report(external ? .externalDisplay : .unavailable)
                return
            }
        }

        if external {
            // Retain the power assertions across display handoff, while leaving the
            // native external-display clamshell policy in macOS’s hands.
            ownsLidHold = false
            lastWrite = -.infinity
            report(.poweredExternalDisplay)
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        if !ownsLidHold || now - lastWrite >= 1.5 {
            guard LidPowerHardware.setLidSleepDisabled(true) else {
                release()
                report(.unavailable)
                return
            }
            ownsLidHold = true
            lastWrite = now
        }
        report(.holding)
    }

    private func release(preserveExternalDisplay: Bool = LidPowerHardware.hasExternalDisplay) {
        if ownsLidHold && !preserveExternalDisplay {
            _ = LidPowerHardware.setLidSleepDisabled(false)
        }
        ownsLidHold = false
        lastWrite = -.infinity
        if systemAssertion != 0 { IOPMAssertionRelease(systemAssertion) }
        if idleAssertion != 0 { IOPMAssertionRelease(idleAssertion) }
        systemAssertion = 0
        idleAssertion = 0
    }

    private func report(_ status: LidPowerStatus) {
        guard status != lastStatus else { return }
        lastStatus = status
        var byte = status.rawValue
        _ = Darwin.write(STDOUT_FILENO, &byte, 1)
    }
}
#else
@MainActor
final class LidPowerSession {
    private var process: Process?
    private var input: Pipe?
    private var output: Pipe?
    private var wantsActive = false
    private let onStatus: (LidPowerStatus?) -> Void

    init(onStatus: @escaping (LidPowerStatus?) -> Void) {
        self.onStatus = onStatus
    }

    func start() {
        wantsActive = true
        guard process == nil else { return }
        guard let executable = Bundle.main.url(forAuxiliaryExecutable: "LidPowerHelper") else {
            onStatus(.unavailable)
            return
        }

        let input = Pipe()
        let output = Pipe()
        let task = Process()
        task.executableURL = executable
        task.standardInput = input
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self, weak task] handle in
            let bytes = handle.availableData
            if bytes.isEmpty { handle.readabilityHandler = nil }
            guard let status = bytes.last.flatMap(LidPowerStatus.init(rawValue:)) else { return }
            DispatchQueue.main.async { [weak self, weak task] in
                guard let self, let task, self.process === task, self.input != nil else { return }
                self.onStatus(status)
            }
        }
        task.terminationHandler = { [weak self] task in
            DispatchQueue.main.async { [weak self] in self?.didExit(task) }
        }

        do {
            try task.run()
            process = task
            self.input = input
            self.output = output
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            onStatus(.unavailable)
        }
    }

    func stop() {
        wantsActive = false
        output?.fileHandleForReading.readabilityHandler = nil
        try? input?.fileHandleForWriting.close()
        input = nil
        onStatus(nil)
    }

    private func didExit(_ task: Process) {
        guard process === task else { return }
        let wasStopping = input == nil
        output?.fileHandleForReading.readabilityHandler = nil
        try? input?.fileHandleForWriting.close()
        input = nil
        output = nil
        process = nil
        if wantsActive {
            if wasStopping { start() } else { onStatus(.unavailable) }
        }
    }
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
