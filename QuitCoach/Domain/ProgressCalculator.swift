import Foundation

struct ProgressSnapshot: Equatable {
    var daysSmokeFree: Int
    var hoursSmokeFree: Double
    var cigarettesNotSmoked: Int
    var moneySaved: Decimal
    var totalSmokeFreeDays: Int
}

enum ProgressCalculator {
    /// Whole calendar days from `from` to `to` in `calendar`, never negative.
    private static func calendarDays(from: Date, to: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)
        ).day ?? 0
        return max(0, days)
    }

    private static func pricePerCigarette(_ profile: QuitProfile) -> Decimal {
        guard profile.cigarettesPerPack > 0 else { return 0 }
        return profile.packPrice / Decimal(profile.cigarettesPerPack)
    }

    /// Cigarettes from slips strictly after `start` and not after `now`.
    private static func slipCigarettes(_ slips: [Slip], after start: Date, now: Date) -> Int {
        slips.filter { $0.date > start && $0.date <= now }.reduce(0) { $0 + max(0, $1.cigarettes) }
    }

    /// Current savings: banked amount plus accrued savings since `savingsAccrualStart`,
    /// minus the price of cigarettes smoked in slips since then. Never below `bankedSavings`.
    private static func money(profile: QuitProfile, slips: [Slip], now: Date, calendar: Calendar) -> Decimal {
        guard let accrual = profile.savingsAccrualStart else { return profile.bankedSavings }
        let price = pricePerCigarette(profile)
        let days = calendarDays(from: accrual, to: now, calendar: calendar)
        let accrued = Decimal(days) * Decimal(profile.cigarettesPerDay) * price
        let spent = Decimal(slipCigarettes(slips, after: accrual, now: now)) * price
        return profile.bankedSavings + max(0, accrued - spent)
    }

    /// `totalSmokeFreeDays` is the completed calendar days since `savingsAccrualStart` minus the distinct
    /// calendar days before today on which a slip was logged since then (never negative). When there is no
    /// accrual start it falls back to `daysSmokeFree`. Days smoke-free before a `setNewQuitDate`
    /// pause are not stored in the profile, so they are not included.
    static func snapshot(profile: QuitProfile, slips: [Slip], now: Date, calendar: Calendar) -> ProgressSnapshot {
        let days: Int
        let hours: Double
        let notSmoked: Int
        let isQuit = profile.phase == .quit
        if isQuit, let start = profile.streakStart {
            days = calendarDays(from: start, to: now, calendar: calendar)
            hours = max(0, now.timeIntervalSince(start) / 3600)
            let raw = days * profile.cigarettesPerDay - slipCigarettes(slips, after: start, now: now)
            notSmoked = max(0, raw)
        } else {
            days = 0
            hours = 0
            notSmoked = 0
        }

        let total: Int
        if let accrual = profile.savingsAccrualStart {
            let span = calendarDays(from: accrual, to: now, calendar: calendar)
            let slipDays = Set(
                slips.filter { $0.date > accrual && $0.date < calendar.startOfDay(for: now) }
                    .map { calendar.startOfDay(for: $0.date) }
            ).count
            total = max(0, span - slipDays)
        } else {
            total = days
        }

        return ProgressSnapshot(
            daysSmokeFree: days,
            hoursSmokeFree: hours,
            cigarettesNotSmoked: notSmoked,
            moneySaved: money(profile: profile, slips: slips, now: now, calendar: calendar),
            totalSmokeFreeDays: total
        )
    }

    /// `restart` moves the streak start forward to the slip date; a slip earlier than the current
    /// streak start (backdated, or before the quit date) never moves it backwards. While preparing,
    /// the streak is untouched. `continueAndLog` leaves the profile unchanged. Slips dated in the
    /// future are the caller's responsibility. Savings are never touched here.
    static func applySlip(_ slip: Slip, to profile: QuitProfile) -> QuitProfile {
        var p = profile
        guard profile.phase == .quit, profile.relapseMode == .restart else { return p }
        p.streakStart = max(profile.streakStart ?? slip.date, slip.date)
        return p
    }

    /// Banks current savings (net of slips), stops accrual and enters the preparing phase.
    /// `slips` and `calendar` are required to compute the net current savings.
    static func setNewQuitDate(
        _ date: Date,
        profile: QuitProfile,
        now: Date,
        slips: [Slip],
        calendar: Calendar
    ) -> QuitProfile {
        var p = profile
        p.bankedSavings = money(profile: profile, slips: slips, now: now, calendar: calendar)
        p.savingsAccrualStart = nil
        p.streakStart = nil
        p.phase = .preparing(quitDate: date)
        return p
    }

    static func reachQuitDateIfNeeded(profile: QuitProfile, now: Date) -> QuitProfile {
        guard case .preparing(let quitDate) = profile.phase, now >= quitDate else { return profile }
        var p = profile
        p.phase = .quit
        p.streakStart = quitDate
        p.savingsAccrualStart = quitDate
        return p
    }
}
