enum OpenLidAwakePolicy {
    // Unknown lid state fails safe: do not prevent idle sleep.
    static func shouldHold(enabled: Bool, lidClosed: Bool?) -> Bool {
        enabled && lidClosed == false
    }
}
