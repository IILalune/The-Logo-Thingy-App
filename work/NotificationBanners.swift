import AppKit
import ApplicationServices

struct BannerArrivals<ID: Hashable> {
    private var seen: [ID: TimeInterval] = [:]
    private var started = false

    mutating func hasArrival(in visible: Set<ID>, at time: TimeInterval) -> Bool {
        seen = seen.filter { time - $0.value < 60 }
        let arrived = started && visible.contains { seen[$0] == nil }
        for id in visible { seen[id] = time }
        started = true
        return arrived
    }
}

@MainActor
final class NotificationBannerMonitor {
    private let task: Task<Void, Never>

    init(onArrival: @escaping @MainActor @Sendable () -> Void,
         onPermissionLost: @escaping @MainActor @Sendable () -> Void) {
        task = Task.detached(priority: .utility) {
            var scanner = Scanner()
            var arrivals = BannerArrivals<BannerID>()
            while !Task.isCancelled {
                guard AXIsProcessTrusted() else {
                    if !Task.isCancelled { await onPermissionLost() }
                    return
                }
                let visible = autoreleasepool { scanner.visibleBanners() }
                if let visible, arrivals.hasArrival(in: visible, at: ProcessInfo.processInfo.systemUptime),
                   !Task.isCancelled {
                    await onArrival()
                }
                do { try await Task.sleep(for: .milliseconds(500), tolerance: .milliseconds(100)) }
                catch { return }
            }
        }
    }

    deinit { task.cancel() }

    private enum BannerID: Hashable {
        case uuid(UUID)
        case element(CFHashCode)
    }

    private struct Scanner {
        private static let bannerSubroles: Set<String> = [
            "AXNotificationCenterBanner", "AXNotificationCenterAlert",
            "AXNotificationCenterBannerStack", "AXNotificationCenterAlertStack",
        ]
        private static let containerRoles: Set<String> = [
            kAXWindowRole, kAXGroupRole, kAXScrollAreaRole, kAXSplitGroupRole, kAXLayoutAreaRole, kAXListRole,
        ]
        private var process: NSRunningApplication?
        private var application: AXUIElement?

        mutating func visibleBanners() -> Set<BannerID>? {
            if process?.isTerminated != false || application == nil {
                process = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
                guard let process else { return [] }
                let element = AXUIElementCreateApplication(process.processIdentifier)
                AXUIElementSetMessagingTimeout(element, 0.12)
                application = element
            }
            guard let application else { return [] }
            var result: CFTypeRef?
            switch AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &result) {
            case .noValue:
                return []
            case .success:
                guard let windows = result as? [AXUIElement] else { return nil }
                var visible = Set<BannerID>()
                var remaining = 64
                for window in windows {
                    scan(window, depth: 0, remaining: &remaining, visible: &visible)
                }
                return visible
            default:
                return nil
            }
        }

        private func scan(_ element: AXUIElement, depth: Int, remaining: inout Int, visible: inout Set<BannerID>) {
            guard remaining > 0, depth <= 8 else { return }
            remaining -= 1
            // Ask only for structure and opaque IDs. Never visit the children of a banner.
            let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXIdentifierAttribute]
            var result: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, [], &result) == .success,
                  let values = result as? [Any], values.count == attributes.count
            else { return }
            let role = values[0] as? String
            let subrole = values[1] as? String
            let identifier = values[2] as? String
            if let subrole, Self.bannerSubroles.contains(subrole) {
                let id = identifier.flatMap(UUID.init(uuidString:)).map(BannerID.uuid) ?? .element(CFHash(element))
                visible.insert(id)
                return
            }
            // Notification history uses the same banner subroles inside this list.
            guard identifier != "AXNotificationListItems",
                  let role, Self.containerRoles.contains(role),
                  depth != 0 || subrole != kAXUnknownSubrole
            else { return }
            var childResult: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childResult) == .success,
               let children = childResult as? [AXUIElement] {
                for child in children {
                    scan(child, depth: depth + 1, remaining: &remaining, visible: &visible)
                }
            }
        }
    }
}
