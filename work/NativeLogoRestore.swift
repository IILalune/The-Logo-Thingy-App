import Foundation

// Re-enable the native controller on release, then ask macOS to recalculate
// its brightness. A successful write alone is not proof of restoration.
enum NativeLogoRestore {
    static func restore(enable: () -> Bool, mode: () -> Int?, refresh: () -> Void) -> Bool {
        guard enable() else { return false }
        refresh()
        guard let current = mode() else { return false }
        return current != 0
    }
}
