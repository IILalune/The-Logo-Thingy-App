@main
struct OpenLidAwakePolicyCheck {
    static func main() {
        precondition(!OpenLidAwakePolicy.shouldHold(enabled: false, lidClosed: false))
        precondition(OpenLidAwakePolicy.shouldHold(enabled: true, lidClosed: false))
        precondition(!OpenLidAwakePolicy.shouldHold(enabled: true, lidClosed: true))
        precondition(!OpenLidAwakePolicy.shouldHold(enabled: true, lidClosed: nil))
        print("Open-lid awake policy checks passed")
    }
}
