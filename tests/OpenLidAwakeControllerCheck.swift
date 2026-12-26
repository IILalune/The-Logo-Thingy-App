import Foundation

@main
struct OpenLidAwakeControllerCheck {
    @MainActor static func main() {
        var lid: Bool? = false
        var acquired = 0
        var released = 0
        var unavailable = false
        let controller = OpenLidAwakeController(onUnavailable: { unavailable = $0 }, readLid: { lid },
            acquire: { acquired += 1; return 42 }, release: { _ in released += 1 })
        controller.setEnabled(true)
        precondition(acquired == 1 && released == 0 && !unavailable)
        lid = true
        controller.refreshForTesting()
        precondition(released == 1)
        lid = nil
        controller.refreshForTesting()
        precondition(acquired == 1)
        lid = false
        controller.refreshForTesting()
        precondition(acquired == 2)
        controller.setEnabled(false)
        precondition(released == 2)
        let denied = OpenLidAwakeController(onUnavailable: { unavailable = $0 }, readLid: { false },
            acquire: { nil }, release: { _ in preconditionFailure("No assertion was acquired") })
        denied.setEnabled(true)
        precondition(unavailable)
        denied.setEnabled(false)
        print("Open-lid awake controller checks passed")
    }
}
