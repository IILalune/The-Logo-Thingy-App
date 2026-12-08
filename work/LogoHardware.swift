import CoreGraphics
import Foundation

final class LogoHardware {
    typealias Write = @convention(c) (AnyObject, Selector, AnyObject, NSString) -> Bool
    typealias Read = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<AnyObject>?
    private let client: NSObject
    private let write: Write
    private let read: Read
    private let writeSelector = NSSelectorFromString("setProperty:forKey:")
    private let readSelector = NSSelectorFromString("copyPropertyForKey:")
    private let mappingKey: NSString = "LEPWMBrightnessNitsMapping"
    private let recoveryKey = "LidBrightnessMappingRecovery"
    private var manualMappingReadyAt: TimeInterval?
    var isManualMappingSettled: Bool {
        guard let manualMappingReadyAt else { return false }
        return ProcessInfo.processInfo.systemUptime >= manualMappingReadyAt
    }

    init?() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard dlopen(path, RTLD_LAZY) != nil,
              let type = NSClassFromString("BrightnessSystemClient") as? NSObject.Type,
              type.instancesRespond(to: writeSelector), type.instancesRespond(to: readSelector)
        else { return nil }
        let object = type.init()
        client = object
        write = unsafeBitCast(object.method(for: writeSelector), to: Write.self)
        read = unsafeBitCast(object.method(for: readSelector), to: Read.self)
    }

    func value(_ key: String) -> Any? {
        read(client, readSelector, key as NSString)?.takeRetainedValue()
    }

    func setEnabled(_ enabled: Bool) -> Bool {
        write(client, writeSelector, NSNumber(value: enabled ? 2 : 0), "LEBacklightMode")
    }

    @discardableResult
    func setLogoFadeDuration(_ seconds: Double) -> Bool {
        write(client, writeSelector, NSNumber(value: seconds), "LEPWMFactorFadeDuration")
    }

    func isolateManualBrightness() -> Bool {
        if manualMappingReadyAt != nil { return true }
        guard let original = value(mappingKey as String) as? [[Double]], original.count >= 2,
              !Self.isFlatMapping(original),
              let state = value("LEPWMState") as? [String: Any],
              let currentNits = (state["PWMNitsPreRestriction"] as? NSNumber)?.doubleValue,
              currentNits.isFinite
        else { return false }
        let nits = min(max(currentNits, 0), 1000)
        let flat = [[0, nits], [Double(Float.greatestFiniteMagnitude), nits]]
        let defaults = UserDefaults.standard
        defaults.set(["original": original, "manual": flat], forKey: recoveryKey)
        // The backup must reach disk before the daemon receives a flat curve.
        guard defaults.synchronize() else {
            defaults.removeObject(forKey: recoveryKey)
            return false
        }
        guard write(client, writeSelector, flat as NSArray, mappingKey) else {
            restoreBrightnessMapping()
            return false
        }
        refreshDisplayMapping()
        // Let corebrightnessd finish its nits ramp before taking over the PWM.
        manualMappingReadyAt = ProcessInfo.processInfo.systemUptime + 0.85
        return true
    }

    @discardableResult
    func restoreBrightnessMapping(defaults: UserDefaults = .standard) -> Bool {
        manualMappingReadyAt = nil
        guard let recovery = defaults.dictionary(forKey: recoveryKey) else { return true }
        guard
              let original = recovery["original"] as? [[Double]],
              let manual = recovery["manual"] as? [[Double]]
        else { return false }
        guard let current = value(mappingKey as String) as? [[Double]] else { return false }
        if current == original {
            defaults.removeObject(forKey: recoveryKey)
            return true
        }
        // corebrightnessd may normalize the flat points, so exact equality
        // with the saved request is insufficient. Keep the backup on any
        // failed or unverified restoration instead of silently discarding it.
        if current == manual || Self.isFlatMapping(current) {
            guard write(client, writeSelector, original as NSArray, mappingKey) else { return false }
            refreshDisplayMapping()
            if let restored = value(mappingKey as String) as? [[Double]], restored == original {
                defaults.removeObject(forKey: recoveryKey)
                return true
            }
        }
        return false
    }

    var hasPendingBrightnessRecovery: Bool {
        UserDefaults.standard.object(forKey: recoveryKey) != nil
    }

    private static func isFlatMapping(_ rows: [[Double]]) -> Bool {
        guard rows.count >= 2, let reference = rows.first?.last, reference.isFinite,
              rows.allSatisfy({ $0.count >= 2 && $0.last?.isFinite == true }) else { return false }
        let tolerance = max(0.0001, abs(reference) * 0.0001)
        return rows.allSatisfy { abs(($0.last ?? reference) - reference) <= tolerance }
    }

    func refreshDisplayMapping() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let library = dlopen(path, RTLD_LAZY) else { return }
        defer { dlclose(library) }
        guard let get = dlsym(library, "DisplayServicesGetBrightness"),
              let set = dlsym(library, "DisplayServicesSetBrightness") else { return }

        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success,
              let display = displays.prefix(Int(count)).first(where: {
                  CGDisplayIsBuiltin($0) != 0 && CGDisplayIsAsleep($0) == 0
              })
        else { return }
        typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32
        var brightness: Float = 0
        if unsafeBitCast(get, to: Getter.self)(display, &brightness) == 0 {
            _ = unsafeBitCast(set, to: Setter.self)(display, brightness)
        }
    }

    func openLogoGateWithLidClosed() -> Bool {
        typealias DeviceWrite = @convention(c) (AnyObject, Selector, AnyObject, NSString, UInt64) -> Bool
        let keyboardSelector = NSSelectorFromString("setProperty:withKey:keyboardID:")
        let displaySelector = NSSelectorFromString("setProperty:withKey:andDisplay:")
        let keyboardIDsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")
        guard lidClosed,
              let keyboardType = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type,
              keyboardType.instancesRespond(to: keyboardIDsSelector),
              let keyboards = keyboardType.init().perform(keyboardIDsSelector)?.takeRetainedValue() as? [NSNumber],
              !keyboards.isEmpty,
              client.responds(to: keyboardSelector), client.responds(to: displaySelector)
        else { return false }

        let displayInfo = value("CBDisplayList") as? [String: Any]
        let displays = displayInfo?["CBDisplayDeviceIDs"] as? [NSNumber] ?? []
        let key = "ClamshellUpdate" as NSString
        let closed = NSNumber(value: 1)
        let setKeyboard = unsafeBitCast(client.method(for: keyboardSelector), to: DeviceWrite.self)
        let setDisplay = unsafeBitCast(client.method(for: displaySelector), to: DeviceWrite.self)
        guard write(client, writeSelector, NSNumber(value: 0), key) else { return false }

        var restoredPeripherals = true
        for keyboard in keyboards {
            if !setKeyboard(client, keyboardSelector, closed, key, keyboard.uint64Value) {
                restoredPeripherals = false
            }
        }
        for display in displays {
            if !setDisplay(client, displaySelector, closed, key, display.uint64Value) {
                restoredPeripherals = false
            }
        }
        if !restoredPeripherals { restoreClosedLogoGate() }
        return restoredPeripherals
    }

    func restoreClosedLogoGate() {
        if lidClosed {
            _ = write(client, writeSelector, NSNumber(value: 1), "ClamshellUpdate")
        }
    }

    var mode: Int? { (value("LEBacklightMode") as? NSNumber)?.intValue }
    var lidClosed: Bool { (value("CBClamshellState") as? NSNumber)?.boolValue == true }
    var logoFadeLevel: Double? {
        let state = value("LEPWMState") as? [String: Any]
        return (state?["Factor"] as? NSNumber)?.doubleValue
    }
}
