import Foundation
import os

/// The evening check-in reminder: one static, localized notification that repeats every day at the
/// evening time. Its id prefix differs from the morning requests (`morning-`), so refreshing one never
/// touches the other. Nothing here runs the model; the text is fixed.
struct EveningReminder: Sendable {
    nonisolated static let idPrefix = "evening-"
    nonisolated static let requestID = "evening-daily"

    let notifications: any NotificationCenterClient
    let reminders: ReminderSettings
    /// False while the app is locked (no active subscription): `schedule()` only removes the request.
    var isEnabled: @Sendable @MainActor () async -> Bool = { true }
    private static let log = Logger(subsystem: "com.lumolab.unlit", category: "evening")

    /// Replaces the pending evening request with one at the current evening time. Idempotent. Without
    /// permission nothing is scheduled (Settings tells the person how to allow notifications).
    func schedule() async {
        await notifications.removeAll(prefix: Self.idPrefix)
        guard await isEnabled() else { return }
        // Never prompts: onboarding asks once (M-9).
        guard await notifications.permission() == .authorized else { return }
        // Locked while asking for the permission: nothing is added.
        guard await isEnabled() else { return }
        do {
            try await notifications.addDaily(
                id: Self.requestID,
                title: MorningMessageScheduler.notificationTitle,
                body: String(localized: "How was your day? Take a minute for your evening check-in."),
                at: reminders.eveningTime
            )
        } catch {
            Self.log.error("Scheduling the evening reminder failed: \(String(describing: error))")
        }
    }
}
