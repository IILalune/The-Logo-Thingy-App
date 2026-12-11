import Darwin
import Foundation

@main
struct RecoveryWatchdogCheck {
    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let helper = directory.appendingPathComponent("helper")
        try "#!/bin/sh\nexec /bin/cat >/dev/null\n".write(to: helper, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)

        let recovery = LogoPowerRecovery(.logoMapping)
        recovery.executableOverride = helper
        precondition(recovery.start() && recovery.isActive)
        guard let pid = recovery.processIdentifierForTesting else { fatalError("Missing helper") }
        precondition(kill(pid, SIGKILL) == 0)
        for _ in 0..<100 where recovery.isActive { usleep(10_000) }
        precondition(!recovery.isActive, "A dead helper must not be considered active")
        precondition(recovery.start() && recovery.isActive, "A dead helper must be replaceable")
        recovery.finish(restore: false)
        precondition(!recovery.isActive)
        print("Recovery watchdog checks passed")
    }
}
