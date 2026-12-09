import Foundation
import os

/// One local notification per milestone still ahead, scheduled at once so iOS delivers it on time even
/// when the app is never opened. Rescheduled whenever the milestone start can change (a restart, a new
/// quit date) and on every foreground; the `milestone-` prefix keeps it apart from morning and evening
/// requests. The text is fixed; nothing here runs the model.
struct MilestoneNotifier: Sendable {
    nonisolated static let idPrefix = "milestone-"

    let notifications: any NotificationCenterClient
    let reminders: ReminderSettings
    var calendar: Calendar = .current
    /// False while the app is locked (no active subscription): `schedule` only removes the requests.
    var isEnabled: @Sendable @MainActor () async -> Bool = { true }
    private static let log = Logger(subsystem: "com.lumolab.unlit", category: "milestones")

    /// Replaces the pending milestone requests with those still ahead of `now`. Idempotent. Never
    /// prompts for permission (onboarding asks once).
    func schedule(profile: QuitProfile?, now: Date) async {
        await notifications.removeAll(prefix: Self.idPrefix)
        guard reminders.milestonesOn, let profile, let start = MilestoneSchedule.start(of: profile) else { return }
        guard await isEnabled() else { return }
        guard await notifications.permission() == .authorized else { return }
        // Locked while asking for the permission: nothing is added.
        guard await isEnabled() else { return }
        let body = String(localized: "Open Unlit and take a moment to celebrate it.")
        for milestone in Milestone.allCases {
            let delivery = MilestoneSchedule.deliveryDate(of: milestone, from: start, calendar: calendar)
            // A milestone already passed is celebrated in the app (this runs only while it is open), so a
            // night one moved to 08:00 must not arrive afterwards.
            guard MilestoneSchedule.date(of: milestone, from: start) > now, delivery > now else { continue }
            let at = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: delivery)
            do {
                try await notifications.add(
                    id: "\(Self.idPrefix)\(milestone.rawValue)", title: milestone.celebrationTitle, body: body, at: at)
            } catch {
                Self.log.error("Scheduling milestone \(milestone.rawValue) failed: \(String(describing: error))")
            }
        }
    }
}
