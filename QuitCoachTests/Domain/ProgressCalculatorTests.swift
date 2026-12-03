import Testing
import Foundation
@testable import QuitCoach

struct ProgressCalculatorTests {
    private func calendar(_ id: String = "UTC") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: id)!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, tz: String = "UTC") -> Date {
        var c = calendar(tz)
        c.timeZone = TimeZone(identifier: tz)!
        return c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func profile(start: Date, mode: RelapseMode = .restart) -> QuitProfile {
        QuitProfile(
            phase: .quit,
            streakStart: start,
            cigarettesPerDay: 20,
            cigarettesPerPack: 20,
            packPrice: 5,
            currencyCode: "EUR",
            reasons: [],
            relapseMode: mode,
            bankedSavings: 0,
            savingsAccrualStart: start
        )
    }

    @Test func snapshot_day3_20perDay_5eurPack20() {
        let start = date(2026, 3, 1, 9)
        let s = ProgressCalculator.snapshot(profile: profile(start: start), slips: [], now: date(2026, 3, 4, 9), calendar: calendar())
        #expect(s.daysSmokeFree == 3)
        #expect(s.cigarettesNotSmoked == 60)
        #expect(s.moneySaved == 15)
        #expect(s.totalSmokeFreeDays == 3)
        #expect(s.hoursSmokeFree == 72)
    }

    @Test func slip_restart_resetsDaysButNotMoney() {
        let start = date(2026, 3, 1, 9)
        let now = date(2026, 3, 6, 9)
        let p = profile(start: start)
        let before = ProgressCalculator.snapshot(profile: p, slips: [], now: now, calendar: calendar())
        let slip = Slip(id: UUID(), date: now, cigarettes: 1, trigger: .stress)
        let after = ProgressCalculator.applySlip(slip, to: p)
        let s = ProgressCalculator.snapshot(profile: after, slips: [slip], now: now, calendar: calendar())
        #expect(s.daysSmokeFree == 0)
        #expect(s.moneySaved >= before.moneySaved - Decimal(string: "0.25")!)
        #expect(s.moneySaved == Decimal(string: "24.75")!)
        #expect(s.cigarettesNotSmoked == 0)
        #expect(s.totalSmokeFreeDays == 4)
    }

    @Test func slip_continue_keepsDays() {
        let start = date(2026, 3, 1, 9)
        let now = date(2026, 3, 6, 9)
        let p = profile(start: start, mode: .continueAndLog)
        let slip = Slip(id: UUID(), date: date(2026, 3, 5, 20), cigarettes: 2, trigger: nil)
        let after = ProgressCalculator.applySlip(slip, to: p)
        #expect(after == p)
        let s = ProgressCalculator.snapshot(profile: after, slips: [slip], now: now, calendar: calendar())
        #expect(s.daysSmokeFree == 5)
        #expect(s.cigarettesNotSmoked == 98)
    }

    @Test func newQuitDate_banksSavingsAndPauses() {
        let start = date(2026, 3, 1, 9)
        let now = date(2026, 3, 4, 9)
        let p = profile(start: start)
        let quitDate = date(2026, 3, 20, 8)
        let paused = ProgressCalculator.setNewQuitDate(quitDate, profile: p, now: now, slips: [], calendar: calendar())
        #expect(paused.bankedSavings == 15)
        #expect(paused.savingsAccrualStart == nil)
        #expect(paused.phase == .preparing(quitDate: quitDate))
        let later = ProgressCalculator.snapshot(profile: paused, slips: [], now: date(2026, 3, 7, 9), calendar: calendar())
        #expect(later.moneySaved == 15)
        #expect(later.daysSmokeFree == 0)
    }

    @Test func reachQuitDate_startsStreak() {
        let quitDate = date(2026, 3, 20, 8)
        var p = profile(start: date(2026, 3, 1))
        p.phase = .preparing(quitDate: quitDate)
        p.streakStart = nil
        p.savingsAccrualStart = nil
        let early = ProgressCalculator.reachQuitDateIfNeeded(profile: p, now: date(2026, 3, 19, 23))
        #expect(early == p)
        let reached = ProgressCalculator.reachQuitDateIfNeeded(profile: p, now: date(2026, 3, 20, 8, 1))
        #expect(reached.phase == .quit)
        #expect(reached.streakStart == quitDate)
        #expect(reached.savingsAccrualStart == quitDate)
    }

    @Test func dstAndTimezone_dayCountStable() {
        let start = date(2026, 3, 29, 23, 30, tz: "Europe/Zagreb")
        let now = date(2026, 3, 31, 8, 0, tz: "America/New_York")
        let s = ProgressCalculator.snapshot(profile: profile(start: start), slips: [], now: now, calendar: calendar("America/New_York"))
        #expect(s.daysSmokeFree == 2)
    }

    @Test func futureStreakStart_neverNegative() {
        let now = date(2026, 3, 1, 9)
        let p = profile(start: date(2026, 3, 5, 9))
        let s = ProgressCalculator.snapshot(profile: p, slips: [], now: now, calendar: calendar())
        #expect(s.daysSmokeFree == 0)
        #expect(s.hoursSmokeFree == 0)
        #expect(s.cigarettesNotSmoked == 0)
        #expect(s.moneySaved == 0)
        #expect(s.totalSmokeFreeDays == 0)
    }

    @Test func moneyNeverBelowBanked() {
        var p = profile(start: date(2026, 3, 1, 9))
        p.bankedSavings = 10
        let slips = [Slip(id: UUID(), date: date(2026, 3, 1, 12), cigarettes: 100, trigger: nil)]
        let s = ProgressCalculator.snapshot(profile: p, slips: slips, now: date(2026, 3, 2, 9), calendar: calendar())
        #expect(s.moneySaved == 10)
    }
}
