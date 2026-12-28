import AppKit
import BetterStatsCore
import Observation
import UserNotifications

/// Shows alerts as macOS notifications. Does nothing until the user turns an alert on.
@Observable final class Notifier: NSObject {
    /// The user does not allow notifications from this app in System Settings.
    private(set) var isDenied = false
    /// Called when the user clicks a notification.
    @ObservationIgnored var onClick: (Alert) -> Void = { _ in }
    /// Called when an alert could not be shown, because the user does not allow notifications.
    @ObservationIgnored var onRefusal: (Alert) -> Void = { _ in }
    @ObservationIgnored private var center: UNUserNotificationCenter?

    func start() {
        // Outside an app bundle, as with `swift run`, asking for the notification centre is a crash.
        guard center == nil, Bundle.main.bundleIdentifier != nil else { return }
        center = .current()
        center?.delegate = self
        refresh()
    }

    /// macOS shows its question only once. Later this just returns the user's answer.
    func askForPermission() async -> Bool {
        start()
        let isAllowed = try? await center?.requestAuthorization(options: [.alert, .sound])
        refresh()
        return isAllowed ?? false
    }

    /// The permission can change in System Settings at any time.
    func refresh() {
        // The answer comes on another thread.
        center?.getNotificationSettings { @Sendable [weak self] settings in
            let isDenied = settings.authorizationStatus == .denied
            Task { @MainActor in self?.isDenied = isDenied }
        }
    }

    func send(_ alert: Alert, _ message: AlertMessage) {
        Task {
            // The first problem may come before the user has answered.
            guard await askForPermission() else { return onRefusal(alert) }
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            // With the same identifier, a new notification replaces the previous one.
            try? await center?.add(UNNotificationRequest(identifier: alert.rawValue, content: content, trigger: nil))
        }
    }

    static func openSystemSettings() {
        let page = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        guard let url = URL(string: "\(page)?id=\(Bundle.main.bundleIdentifier ?? "")") else { return }
        NSWorkspace.shared.open(url)
    }
}

extension Notifier: UNUserNotificationCenterDelegate {
    /// Without this, macOS shows nothing while the Settings window is in front.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let alert = Alert(rawValue: response.notification.request.identifier) else { return }
        await MainActor.run { onClick(alert) }
    }
}
