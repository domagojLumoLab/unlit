import Foundation
import UserNotifications

/// Whether the person allows notifications, as far as the app can tell.
enum NotificationPermission: Sendable, Equatable {
    case notDetermined, denied, authorized
}

/// The slice of `UNUserNotificationCenter` the app needs, so scheduling can be tested without the system.
protocol NotificationCenterClient: Sendable {
    /// Asks for permission (the system only prompts the first time) and returns whether it is granted.
    func requestAuthorization() async -> Bool
    /// The current permission, without prompting.
    func permission() async -> NotificationPermission
    func pendingIDs() async -> [String]
    /// Schedules a one-shot local notification at the calendar `at` (replaces one with the same `id`).
    func add(id: String, title: String, body: String, at: DateComponents) async throws
    /// Schedules a notification that repeats every day at the hour and minute of `at` (replaces one with the same `id`).
    func addDaily(id: String, title: String, body: String, at: DateComponents) async throws
    /// Removes every pending request whose identifier starts with `prefix`.
    func removeAll(prefix: String) async
}

struct SystemNotificationCenterClient: NotificationCenterClient {
    private var center: UNUserNotificationCenter { .current() }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func permission() async -> NotificationPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .authorized
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    func pendingIDs() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    func add(id: String, title: String, body: String, at: DateComponents) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func addDaily(id: String, title: String, body: String, at: DateComponents) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // Only the time of day: a date would make the repeating trigger fire once a year.
        let time = DateComponents(hour: at.hour, minute: at.minute)
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func removeAll(prefix: String) async {
        let ids = await pendingIDs().filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}
