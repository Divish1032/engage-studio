import Foundation
import UserNotifications

@MainActor
public final class NotificationService {
    private let isBundledApp: Bool

    public init() {
        self.isBundledApp = Bundle.main.bundleIdentifier != nil &&
            Bundle.main.bundleURL.pathExtension == "app"
    }

    public func requestAuthorizationIfNeeded() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    public func notifyDraftReady(platformName: String, count: Int, duration: Double) {
        guard isBundledApp else { return }
        let content = UNMutableNotificationContent()
        content.title = "Drafts Ready — \(platformName)"
        content.body = "Generated \(count) option\(count == 1 ? "" : "s") in \(String(format: "%.1fs", duration))."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "engage-draft-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }
}
