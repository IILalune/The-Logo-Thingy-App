import Foundation

@main
struct SandboxProbe {
    static func main() {
        guard CommandLine.arguments.count == 2,
              let helper = Bundle.main.url(forAuxiliaryExecutable: "LidPowerHelper") else {
            print("Probe setup failed")
            exit(2)
        }
        // The path is this public source file, not a user's private document.
        let readable = FileManager.default.contents(atPath: CommandLine.arguments[1]) != nil
        print("Workspace source readable outside container: \(readable)")

        let input = Pipe()
        let child = Process()
        child.executableURL = helper
        child.arguments = ["--restore-logo-mapping"]
        child.standardInput = input
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        do {
            try child.run()
            // C cancels restoration before the helper touches hardware.
            try input.fileHandleForWriting.write(contentsOf: Data([67]))
            try input.fileHandleForWriting.close()
            child.waitUntilExit()
            print("Inherited helper exit status: \(child.terminationStatus)")
            if readable || child.terminationStatus != 0 { exit(1) }
        } catch {
            print("Helper launch failed: \(error.localizedDescription)")
            exit(1)
        }
    }
}
