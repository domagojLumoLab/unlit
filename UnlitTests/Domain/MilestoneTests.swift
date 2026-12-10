import Foundation
import Testing
@testable import Unlit

struct MilestoneTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zagreb")!
        return c
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func profile(phase: QuitPhase = .quit, streakStart: Date?, accrual: Date? = nil) -> QuitProfile {
        QuitProfile(
            phase: phase, streakStart: streakStart, cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 7,
            currencyCode: "EUR", savingsAccrualStart: accrual)
    }

    // MARK: Milestones

    @Test func hours_matchTheSpec() {
        #expect(Milestone.allCases.map(\.hours) == [24, 72, 168, 336, 504, 720, 2160, 4320, 8760])
    }

    @Test func start_quit_isStreakStart() {
        let start = Self.date(2026, 12, 1, 10)
        #expect(MilestoneSchedule.start(of: Self.profile(streakStart: start)) == start)
    }

    @Test func start_preparing_isQuitDate() {
        let quit = Self.date(2026, 12, 20, 0)
        #expect(MilestoneSchedule.start(of: Self.profile(phase: .preparing(quitDate: quit), streakStart: nil)) == quit)
    }

    @Test func start_quitWithoutStreak_isNil() {
        #expect(MilestoneSchedule.start(of: Self.profile(streakStart: nil)) == nil)
    }

    @Test func reached_after73Hours_isDay1AndDay3() {
        let start = Self.date(2026, 12, 1, 10)
        let now = start.addingTimeInterval(73 * 3600)
        #expect(MilestoneSchedule.reached(from: start, now: now) == [.day1, .day3])
    }

    @Test func reached_beforeStart_isEmpty() {
        let start = Self.date(2026, 12, 1, 10)
        #expect(MilestoneSchedule.reached(from: start, now: start.addingTimeInterval(-3600)).isEmpty)
    }

    // MARK: Delivery

    @Test func deliveryDate_daytime_isTheMoment() {
        let start = Self.date(2026, 12, 1, 10)
        #expect(MilestoneSchedule.deliveryDate(of: .day1, from: start, calendar: Self.calendar) == Self.date(2026, 12, 2, 10))
    }

    @Test func deliveryDate_lateEvening_movesToNextMorning() {
        let start = Self.date(2026, 12, 1, 23, 30)
        #expect(MilestoneSchedule.deliveryDate(of: .day1, from: start, calendar: Self.calendar) == Self.date(2026, 12, 3, 8))
    }

    @Test func deliveryDate_earlyMorning_movesToSameMorning() {
        let start = Self.date(2026, 12, 1, 3)
        #expect(MilestoneSchedule.deliveryDate(of: .day1, from: start, calendar: Self.calendar) == Self.date(2026, 12, 2, 8))
    }

    @Test func deliveryDate_exactly0800_staysAndExactly2200_moves() {
        let eight = Self.date(2026, 12, 1, 8)
        #expect(MilestoneSchedule.deliveryDate(of: .day1, from: eight, calendar: Self.calendar) == Self.date(2026, 12, 2, 8))
        let ten = Self.date(2026, 12, 1, 22)
        #expect(MilestoneSchedule.deliveryDate(of: .day1, from: ten, calendar: Self.calendar) == Self.date(2026, 12, 3, 8))
    }

    // MARK: Celebrating

    @Test func toCelebrate_severalPassed_isNewest() {
        #expect(MilestoneSchedule.toCelebrate(reached: [.day1, .day3, .week1], last: .day1) == .week1)
    }

    @Test func toCelebrate_nothingCelebratedYet_isNewest() {
        #expect(MilestoneSchedule.toCelebrate(reached: [.day1, .day3], last: nil) == .day3)
    }

    @Test func toCelebrate_nothingNew_isNil() {
        #expect(MilestoneSchedule.toCelebrate(reached: [.day1, .day3], last: .day3) == nil)
        #expect(MilestoneSchedule.toCelebrate(reached: [], last: nil) == nil)
    }

    @Test func memory_otherStart_readsNil() {
        let memory = MilestoneMemory(defaults: UserDefaults(suiteName: "milestone-tests-\(UUID().uuidString)")!)
        let a = Self.date(2026, 12, 1, 10)
        let b = Self.date(2026, 12, 5, 10)
        memory.markCelebrated(.day3, for: a)
        #expect(memory.lastCelebrated(for: b) == nil)
        #expect(memory.lastCelebrated(for: a) == .day3)
    }

    @Test func isRepeat_afterRestart_true() {
        let accrual = Self.date(2026, 11, 1, 10)
        #expect(MilestoneSchedule.isRepeat(Self.profile(streakStart: Self.date(2026, 12, 1, 10), accrual: accrual)))
    }

    @Test func isRepeat_freshQuit_false() {
        let start = Self.date(2026, 12, 1, 10)
        #expect(!MilestoneSchedule.isRepeat(Self.profile(streakStart: start, accrual: start)))
    }

    @Test func isRepeat_nilAccrual_false() {
        #expect(!MilestoneSchedule.isRepeat(Self.profile(streakStart: Self.date(2026, 12, 1, 10), accrual: nil)))
    }

    // MARK: Rows

    @Test func rows_afterFourDays_twoReachedOneNext() {
        let start = Self.date(2026, 12, 1, 10)
        let rows = MilestoneSchedule.rows(from: start, now: start.addingTimeInterval(4 * 24 * 3600))
        #expect(rows.map(\.milestone) == Milestone.allCases)
        #expect(rows[0].state == .reached(Self.date(2026, 12, 2, 10)))
        #expect(rows[1].state == .reached(Self.date(2026, 12, 4, 10)))
        #expect(rows[2].state == .next(Self.date(2026, 12, 8, 10)))
        #expect(rows[3...].allSatisfy { $0.state == .later })
    }

    @Test func rows_noStart_allLater() {
        #expect(MilestoneSchedule.rows(from: nil, now: Self.date(2026, 12, 1, 10)).allSatisfy { $0.state == .later })
    }

    @Test func rows_allReached_noNext() {
        let start = Self.date(2024, 1, 1, 10)
        let rows = MilestoneSchedule.rows(from: start, now: Self.date(2026, 12, 1, 10))
        #expect(rows.allSatisfy { if case .reached = $0.state { true } else { false } })
    }

    // MARK: Medals and the week streak

    @Test func threeWeeks_sitsBetweenTwoWeeksAndAMonth() {
        #expect(Milestone.week2 < .week3)
        #expect(Milestone.week3 < .month1)
        #expect(Milestone.week3.previous == .week2)
        #expect(Milestone.month1.previous == .week3)
        #expect(Milestone.day1.previous == nil)
    }

    /// Stored values (last celebrated milestone, notification ids) keep meaning what they meant.
    @Test func rawValues_ofExistingMilestones_neverChange() {
        #expect([Milestone.day1, .day3, .week1, .week2, .month1, .month3, .month6, .year1].map(\.rawValue)
            == [0, 1, 2, 3, 4, 5, 6, 7])
        #expect(Set(Milestone.allCases.map(\.rawValue)).count == Milestone.allCases.count)
    }

    @Test func toCelebrate_threeWeeksAfterTwo() {
        #expect(MilestoneSchedule.toCelebrate(reached: [.day1, .day3, .week1, .week2, .week3], last: .week2) == .week3)
        #expect(MilestoneSchedule.toCelebrate(reached: [.day1, .day3, .week1, .week2, .week3], last: .week3) == nil)
    }

    @Test func medalTiers_growWithTime() {
        #expect([Milestone.day1, .day3, .week1].allSatisfy { $0.tier == .bronze })
        #expect([Milestone.week2, .week3, .month1].allSatisfy { $0.tier == .silver })
        #expect([Milestone.month3, .month6, .year1].allSatisfy { $0.tier == .gold })
    }

    @Test func weekStreak_beforeAWeek_isNil() {
        #expect(WeekStreak(hoursSmokeFree: 167.9) == nil)
    }

    @Test func weekStreak_countsWholeWeeksAndDaysIntoTheNext() {
        let streak = WeekStreak(hoursSmokeFree: 2 * 168 + 3 * 24 + 5)
        #expect(streak?.weeks == 2)
        #expect(streak?.daysIntoNextWeek == 3)
    }

    @Test func weekStreak_exactlyThreeWeeks() {
        let streak = WeekStreak(hoursSmokeFree: 3 * 168)
        #expect(streak?.weeks == 3)
        #expect(streak?.daysIntoNextWeek == 0)
    }
}
