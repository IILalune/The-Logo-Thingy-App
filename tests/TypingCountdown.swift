import Foundation

@main
struct TypingCountdownCheck {
    static func main() {
        var keys = KeyCountdown()
        keys.add(at: 10.0)
        keys.add(at: 10.4)
        keys.add(at: 9.8) // Queued events can arrive out of order.
        precondition(keys.activeCount(at: 10.5, lifetime: 1) == 3)
        precondition(keys.activeCount(at: 10.8, lifetime: 1) == 2)
        precondition(keys.activeCount(at: 11.0, lifetime: 1) == 1)
        precondition(keys.activeCount(at: 11.4, lifetime: 1) == 0)
        keys.add(at: .infinity)
        precondition(keys.activeCount(at: 12, lifetime: 1) == 0)
        print("Typing countdown checks passed")
    }
}
