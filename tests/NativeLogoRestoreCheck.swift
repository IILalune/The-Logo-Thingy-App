import Foundation

@main
struct NativeLogoRestoreCheck {
    static func main() {
        var mode = 0
        var refreshes = 0
        let restored = NativeLogoRestore.restore(enable: { mode = 2; return true },
                                                 mode: { mode }, refresh: { refreshes += 1 })
        precondition(restored && mode == 2 && refreshes == 1)
        refreshes = 0
        let rejected = NativeLogoRestore.restore(enable: { false }, mode: { 0 }, refresh: { refreshes += 1 })
        precondition(!rejected && refreshes == 0)
        let unconfirmed = NativeLogoRestore.restore(enable: { true }, mode: { 0 }, refresh: {})
        precondition(!unconfirmed)
        let unavailable = NativeLogoRestore.restore(enable: { true }, mode: { nil }, refresh: {})
        precondition(!unavailable)
        print("Native logo restore checks passed")
    }
}
