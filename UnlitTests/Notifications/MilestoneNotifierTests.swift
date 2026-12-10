import Foundation
import Testing
@testable import Unlit

@MainActor
struct MilestoneNotifierTests {
    static let calendar = MilestoneTests.calendar
    static let start = MilestoneTests.date(2026, 12, 1, 10)

    static func notifier(
        center: FakeNotificationCenter, settings: ReminderSettings = ReminderSettings(defaults: freshDefaults()),
        enabled: Bool = true
    ) -> MilestoneNotifier {
        MilestoneNotifier(notifications: center, reminders: settings, calendar: calendar, isEnabled: { enabled })
    }

    static func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "milestone-notifier-\(UUID().uuidString)")! }

    static func profile(start: Date) -> QuitProfile { MilestoneTests.profile(streakStart: start, accrual: start) }

    static func date(of item: FakeNotificationCenter.Item) -> Date? { calendar.date(from: item.at) }

    @Test func schedule_freshQuit_addsAllEight() async {
        let center = FakeNotificationCenter()
        await Self.notifier(center: center).schedule(profile: Self.profile(start: Self.start), now: Self.start)
        #expect(center.items.map(\.id).sorted() == (0..<9).map { "milestone-\($0)" })
        let day1 = center.items.first { $0.id == "milestone-0" }
        #expect(day1?.title == Milestone.day1.celebrationTitle)
        #expect(day1.flatMap(Self.date) == MilestoneTests.date(2026, 12, 2, 10))
        #expect(center.items.allSatisfy { !$0.repeats })
    }

    @Test func schedule_quitTenDaysAgo_addsOnlyFuture() async {
        let center = FakeNotificationCenter()
        let now = Self.start.addingTimeInterval(10 * 24 * 3600)
        await Self.notifier(center: center).schedule(profile: Self.profile(start: Self.start), now: now)
        #expect(center.items.map(\.id).sorted() == ["milestone-3", "milestone-4", "milestone-5", "milestone-6", "milestone-7", "milestone-8"])
    }

    /// A milestone already passed (celebrated in the app) gets no notification, even one moved to 08:00.
    @Test func schedule_passedAtNight_noLateNotification() async {
        let center = FakeNotificationCenter()
        let start = MilestoneTests.date(2025, 12, 1, 0)
        let now = start.addingTimeInterval(8760 * 3600 + 7 * 3600)
        await Self.notifier(center: center).schedule(profile: Self.profile(start: start), now: now)
        #expect(center.items.isEmpty)
    }

    @Test func schedule_quitTwoYearsAgo_addsNone() async {
        let center = FakeNotificationCenter()
        let now = Self.start.addingTimeInterval(2 * 365 * 24 * 3600)
        await Self.notifier(center: center).schedule(profile: Self.profile(start: Self.start), now: now)
        #expect(center.items.isEmpty)
    }

    @Test func schedule_rescheduleAfterRestart_replacesOld() async {
        let center = FakeNotificationCenter()
        let notifier = Self.notifier(center: center)
        await notifier.schedule(profile: Self.profile(start: Self.start), now: Self.start)
        let restart = Self.start.addingTimeInterval(5 * 24 * 3600)
        await notifier.schedule(profile: Self.profile(start: restart), now: restart)
        #expect(center.items.count == 9)
        let day1 = center.items.first { $0.id == "milestone-0" }
        #expect(day1.flatMap(Self.date) == MilestoneTests.date(2026, 12, 7, 10))
    }

    @Test func schedule_leavesOtherRequestsAlone() async throws {
        let center = FakeNotificationCenter()
        try await center.addDaily(id: "evening-daily", title: "t", body: "b", at: DateComponents(hour: 21, minute: 0))
        await Self.notifier(center: center).schedule(profile: Self.profile(start: Self.start), now: Self.start)
        #expect(center.items.contains { $0.id == "evening-daily" })
    }

    @Test func schedule_toggleOff_removesAll() async {
        let center = FakeNotificationCenter()
        let settings = ReminderSettings(defaults: Self.freshDefaults())
        let notifier = Self.notifier(center: center, settings: settings)
        #expect(settings.milestonesOn)
        await notifier.schedule(profile: Self.profile(start: Self.start), now: Self.start)
        settings.setMilestonesOn(false)
        await notifier.schedule(profile: Self.profile(start: Self.start), now: Self.start)
        #expect(center.items.isEmpty)
        #expect(!settings.milestonesOn)
    }

    @Test func schedule_locked_addsNone() async {
        let center = FakeNotificationCenter()
        await Self.notifier(center: center, enabled: false).schedule(profile: Self.profile(start: Self.start), now: Self.start)
        #expect(center.items.isEmpty)
    }

    @Test func schedule_notAuthorized_addsNone_neverPrompts() async {
        let center = FakeNotificationCenter(authorized: false)
        await Self.notifier(center: center).schedule(profile: Self.profile(start: Self.start), now: Self.start)
        #expect(center.items.isEmpty)
        #expect(center.authorizationCalls == 0)
    }

    @Test func schedule_noProfile_removesAndAddsNone() async {
        let center = FakeNotificationCenter()
        let notifier = Self.notifier(center: center)
        await notifier.schedule(profile: Self.profile(start: Self.start), now: Self.start)
        await notifier.schedule(profile: nil, now: Self.start)
        #expect(center.items.isEmpty)
    }

    @Test func schedule_nightMoment_atEight() async {
        let center = FakeNotificationCenter()
        let lateStart = MilestoneTests.date(2026, 12, 1, 23, 30)
        await Self.notifier(center: center).schedule(profile: Self.profile(start: lateStart), now: lateStart)
        let day1 = center.items.first { $0.id == "milestone-0" }
        #expect(day1.flatMap(Self.date) == MilestoneTests.date(2026, 12, 3, 8))
    }

    @Test func schedule_preparing_countsFromQuitDate() async {
        let center = FakeNotificationCenter()
        let quit = MilestoneTests.date(2026, 12, 20, 9)
        let profile = MilestoneTests.profile(phase: .preparing(quitDate: quit), streakStart: nil)
        await Self.notifier(center: center).schedule(profile: profile, now: Self.start)
        let day1 = center.items.first { $0.id == "milestone-0" }
        #expect(day1.flatMap(Self.date) == MilestoneTests.date(2026, 12, 21, 9))
    }
}
