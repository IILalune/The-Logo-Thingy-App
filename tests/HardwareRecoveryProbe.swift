import Foundation

@main
struct HardwareRecoveryProbe {
    static func main() {
        guard CommandLine.arguments.count == 2,
              let data = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])),
              let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let recovery = plist["LidBrightnessMappingRecovery"] as? [String: Any],
              let original = recovery["original"] as? [[Double]],
              let manual = recovery["manual"] as? [[Double]],
              let hardware = LogoHardware(),
              let current = hardware.value("LEPWMBrightnessNitsMapping") as? [[Double]] else {
            print("Recovery comparison unavailable")
            exit(2)
        }
        print("Matches original mapping: \(current == original)")
        print("Matches manual mapping: \(current == manual)")
        exit(current == original ? 0 : 1)
    }
}
