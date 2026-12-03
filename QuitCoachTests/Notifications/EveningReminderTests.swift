import Testing
import Foundation
@testable import QuitCoach

@MainActor
struct EveningReminderTests {
    static func settings() -> (ReminderSettings, UserDefaults) {
        let defaults = UserDefaults(suiteName: "reminder-tests-\(UUID().uuidString)")!
        return (ReminderSettings(defaults: defaults), defaults)
    }

    // MARK: - ReminderSettings

    @Test func defaults_are0800And2100() {
        let (settings, _) = Self.settings()
        #expect(settings.morningTime == DateComponents(hour: 8, minute: 0))
        #expect(settings.eveningTime == DateComponents(hour: 21, minute: 0))
        #expect(settings.eveningTime == MorningMessageScheduler.defaultEveningTime)
    }

    @Test func times_persistInTheDefaults() {
        let (settings, defaults) = Self.settings()
        #expect(settings.setMorningTime(DateComponents(hour: 6, minute: 45)))
        #expect(settings.setEveningTime(DateComponents(hour: 22, minute: 10)))
        let reopened = ReminderSettings(defaults: defaults)
        #expect(reopened.morningTime == DateComponents(hour: 6, minute: 45))
        #expect(reopened.eveningTime == DateComponents(hour: 22, minute: 10))
    }

    @Test(arguments: [
        DateComponents(hour: 24, minute: 0), DateComponents(hour: 0, minute: 60),
        DateComponents(hour: -1, minute: 0), DateComponents(hour: 5), DateComponents(),
    ])
    func invalidTimes_areRejected(time: DateComponents) {
        let (settings, _) = Self.settings()
        #expect(!ReminderSettings.isValid(time))
        #expect(!settings.setMorningTime(time))
        #expect(!settings.setEveningTime(time))
        #expect(settings.morningTime == DateComponents(hour: 8, minute: 0))
    }

    @Test func boundaries_areValid() {
        #expect(ReminderSettings.isValid(DateComponents(hour: 0, minute: 0)))
        #expect(ReminderSettings.isValid(DateComponents(hour: 23, minute: 59)))
    }

    // MARK: - EveningReminder

    @Test func schedule_addsOneRepeatingRequest_atTheEveningTime() async {
        let (settings, _) = Self.settings()
        let center = FakeNotificationCenter()
        let reminder = EveningReminder(notifications: center, reminders: settings)
        await reminder.schedule()
        #expect(center.items.count == 1)
        let item = center.items[0]
        #expect(item.id.hasPrefix("evening-"))
        #expect(!item.id.hasPrefix("morning-"))
        #expect(item.repeats)
        #expect(item.at == DateComponents(hour: 21, minute: 0))
        #expect(item.title == "Quit Coach")
        #expect(!item.body.isEmpty)
    }

    @Test func schedule_isIdempotent_andFollowsTheSetting() async {
        let (settings, _) = Self.settings()
        let center = FakeNotificationCenter()
        let reminder = EveningReminder(notifications: center, reminders: settings)
        await reminder.schedule()
        await reminder.schedule()
        #expect(center.items.count == 1)
        _ = settings.setEveningTime(DateComponents(hour: 19, minute: 30))
        await reminder.schedule()
        #expect(center.items.map(\.at) == [DateComponents(hour: 19, minute: 30)])
    }

    @Test func schedule_leavesMorningRequestsAlone() async throws {
        let (settings, _) = Self.settings()
        let center = FakeNotificationCenter()
        try await center.add(id: "morning-2026-12-04", title: "Quit Coach", body: "Hi", at: DateComponents(hour: 8))
        await EveningReminder(notifications: center, reminders: settings).schedule()
        #expect(Set(center.items.map(\.id)).contains("morning-2026-12-04"))
        #expect(center.items.count == 2)
    }

    @Test func morningRefresh_leavesTheEveningRequestAlone() async throws {
        // The morning scheduler removes only its own prefix.
        let center = FakeNotificationCenter()
        try await center.addDaily(id: "evening-daily", title: "Quit Coach", body: "Hi", at: DateComponents(hour: 21))
        try await center.add(id: "morning-2026-12-04", title: "Quit Coach", body: "Hi", at: DateComponents(hour: 8))
        await center.removeAll(prefix: "morning-")
        #expect(center.items.map(\.id) == ["evening-daily"])
    }

    @Test func schedule_withoutPermission_addsNothing() async {
        let (settings, _) = Self.settings()
        let center = FakeNotificationCenter(authorized: false)
        await EveningReminder(notifications: center, reminders: settings).schedule()
        #expect(center.items.isEmpty)
    }
}
