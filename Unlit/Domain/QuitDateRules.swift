import Foundation

/// The rule for a (new) quit date, shared by onboarding and the home screen:
/// a calendar day from today up to 60 days ahead.
enum QuitDateRules {
    static let maxDaysAhead = 60

    /// Whole calendar days from today to the day of `date` (negative = past).
    static func dayOffset(of date: Date, now: Date, calendar: Calendar) -> Int {
        calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
        ).day ?? Int.max
    }

    static func isValid(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        (0...maxDaysAhead).contains(dayOffset(of: date, now: now, calendar: calendar))
    }

    static func range(now: Date, calendar: Calendar) -> ClosedRange<Date> {
        let today = calendar.startOfDay(for: now)
        return today...(calendar.date(byAdding: .day, value: maxDaysAhead, to: today) ?? today)
    }

    /// The profile after choosing `date` as the new quit date, or `nil` when `date` breaks the rule.
    /// Savings so far are banked (never reset). A future day starts at its start; today starts now
    /// (not at midnight, which would count hours already smoked through as smoke-free), so it enters
    /// the quit phase at once. Used by the home screen and Settings.
    static func profile(
        settingQuitDate date: Date, profile: QuitProfile, slips: [Slip], now: Date, calendar: Calendar
    ) -> QuitProfile? {
        guard isValid(date, now: now, calendar: calendar) else { return nil }
        let isToday = dayOffset(of: date, now: now, calendar: calendar) == 0
        let updated = ProgressCalculator.setNewQuitDate(
            isToday ? now : calendar.startOfDay(for: date),
            profile: profile, now: now, slips: slips, calendar: calendar
        )
        return ProgressCalculator.reachQuitDateIfNeeded(profile: updated, now: now)
    }
}
