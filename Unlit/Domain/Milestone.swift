import Foundation

/// A smoke-free stretch worth celebrating, counted from the milestone start (see `MilestoneSchedule.start`).
/// Each one is a medal in the milestones grid.
///
/// Raw values are stored (the last celebrated milestone, notification ids) and never change; a
/// milestone added later gets the next free number. Order comes from `hours`, not the raw value.
enum Milestone: Int, CaseIterable, Comparable, Sendable {
    case day1 = 0, day3 = 1, week1 = 2, week2 = 3, week3 = 8, month1 = 4, month3 = 5, month6 = 6, year1 = 7

    static func < (lhs: Milestone, rhs: Milestone) -> Bool { lhs.hours < rhs.hours }

    /// The milestone just before this one, if any.
    var previous: Milestone? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index > 0 else { return nil }
        return all[index - 1]
    }

    /// The medal's metal: bronze in the first week, silver up to a month, gold after.
    var tier: MedalTier {
        switch self {
        case .day1, .day3, .week1: .bronze
        case .week2, .week3, .month1: .silver
        case .month3, .month6, .year1: .gold
        }
    }

    /// The symbol on the medal.
    var symbol: String {
        switch self {
        case .day1: "sunrise.fill"
        case .day3: "leaf.fill"
        case .week1: "star.fill"
        case .week2: "heart.fill"
        case .week3: "bolt.heart.fill"
        case .month1: "lungs.fill"
        case .month3: "figure.run"
        case .month6: "mountain.2.fill"
        case .year1: "crown.fill"
        }
    }

    /// Hours from the start: a month is 30 days, three months 90, half a year 180, a year 365.
    var hours: Double {
        switch self {
        case .day1: 24
        case .day3: 72
        case .week1: 168
        case .week2: 336
        case .week3: 504
        case .month1: 720
        case .month3: 2160
        case .month6: 4320
        case .year1: 8760
        }
    }

    /// Short name for the milestones list.
    var name: String {
        switch self {
        case .day1: String(localized: "24 hours")
        case .day3: String(localized: "3 days")
        case .week1: String(localized: "1 week")
        case .week2: String(localized: "2 weeks")
        case .week3: String(localized: "3 weeks")
        case .month1: String(localized: "1 month")
        case .month3: String(localized: "3 months")
        case .month6: String(localized: "6 months")
        case .year1: String(localized: "1 year")
        }
    }

    /// Title of the celebration and of the notification.
    var celebrationTitle: String {
        switch self {
        case .day1: String(localized: "Your first day without a cigarette!")
        case .day3: String(localized: "Three days without a cigarette!")
        case .week1: String(localized: "A whole week without a cigarette!")
        case .week2: String(localized: "Two weeks without a cigarette!")
        case .week3: String(localized: "Three weeks without a cigarette!")
        case .month1: String(localized: "A month without a cigarette!")
        case .month3: String(localized: "Three months without a cigarette!")
        case .month6: String(localized: "Half a year without a cigarette!")
        case .year1: String(localized: "A whole year without a cigarette!")
        }
    }
}

enum MedalTier: Sendable {
    case bronze, silver, gold
}

/// Whole smoke-free weeks in a row, shown on Home once the first week is done.
struct WeekStreak: Equatable, Sendable {
    let weeks: Int
    /// Full days already done in the week under way, 0 to 6.
    let daysIntoNextWeek: Int

    /// `nil` before the first full week.
    init?(hoursSmokeFree: Double) {
        let weeks = Int(hoursSmokeFree / 168)
        guard weeks >= 1 else { return nil }
        self.weeks = weeks
        daysIntoNextWeek = Int((hoursSmokeFree - Double(weeks) * 168) / 24)
    }
}

/// When milestones fall, which are reached, and which one to celebrate. Pure functions.
enum MilestoneSchedule {
    /// Notifications are not sent at night: a moment from 22:00 to before 08:00 is notified at 08:00.
    static let quietFromHour = 22
    static let quietUntilHour = 8

    /// The streak start once quit; the quit date while preparing (milestones start counting then).
    static func start(of profile: QuitProfile) -> Date? {
        switch profile.phase {
        case .quit: profile.streakStart
        case .preparing(let quitDate): quitDate
        }
    }

    static func date(of milestone: Milestone, from start: Date) -> Date {
        start.addingTimeInterval(milestone.hours * 3600)
    }

    /// Reached milestones, smallest first.
    static func reached(from start: Date, now: Date) -> [Milestone] {
        Milestone.allCases.filter { date(of: $0, from: start) <= now }
    }

    /// The milestone's moment, moved to 08:00 when it falls in the quiet night hours.
    static func deliveryDate(of milestone: Milestone, from start: Date, calendar: Calendar) -> Date {
        let moment = date(of: milestone, from: start)
        let hour = calendar.component(.hour, from: moment)
        let day = calendar.startOfDay(for: moment)
        if hour >= quietFromHour {
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            return calendar.date(bySettingHour: quietUntilHour, minute: 0, second: 0, of: next) ?? moment
        }
        if hour < quietUntilHour {
            return calendar.date(bySettingHour: quietUntilHour, minute: 0, second: 0, of: day) ?? moment
        }
        return moment
    }

    /// The newest reached milestone not celebrated yet; older ones that passed meanwhile are skipped.
    static func toCelebrate(reached: [Milestone], last: Milestone?) -> Milestone? {
        guard let newest = reached.max() else { return nil }
        if let last, newest <= last { return nil }
        return newest
    }

    /// One row per milestone for the list: reached (with its date), the next one, or later.
    static func rows(from start: Date?, now: Date) -> [MilestoneRow] {
        guard let start else { return Milestone.allCases.map { MilestoneRow(milestone: $0, state: .later) } }
        var nextGiven = false
        return Milestone.allCases.map { milestone in
            let moment = date(of: milestone, from: start)
            if moment <= now { return MilestoneRow(milestone: milestone, state: .reached(moment)) }
            if !nextGiven {
                nextGiven = true
                return MilestoneRow(milestone: milestone, state: .next(moment))
            }
            return MilestoneRow(milestone: milestone, state: .later)
        }
    }

    /// True when the count was restarted after a slip: savings started before the current streak.
    static func isRepeat(_ profile: QuitProfile) -> Bool {
        guard let accrual = profile.savingsAccrualStart, let start = profile.streakStart else { return false }
        return accrual < start
    }
}

/// The last milestone celebrated in the app, for one milestone start. A new start (a restart, a new
/// quit date) reads as nothing celebrated, so its milestones are celebrated again.
struct MilestoneMemory: Sendable {
    // UserDefaults is documented as thread-safe but is not declared Sendable.
    private nonisolated(unsafe) let defaults: UserDefaults
    private static let startKey = "MilestoneMemory.start"
    private static let milestoneKey = "MilestoneMemory.milestone"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func lastCelebrated(for start: Date) -> Milestone? {
        guard let stored = defaults.object(forKey: Self.startKey) as? Double,
              stored == start.timeIntervalSince1970,
              let raw = defaults.object(forKey: Self.milestoneKey) as? Int
        else { return nil }
        return Milestone(rawValue: raw)
    }

    func markCelebrated(_ milestone: Milestone, for start: Date) {
        defaults.set(start.timeIntervalSince1970, forKey: Self.startKey)
        defaults.set(milestone.rawValue, forKey: Self.milestoneKey)
    }
}

/// What the celebration screen shows for one reached milestone.
struct MilestoneCelebration: Identifiable, Equatable {
    let milestone: Milestone
    /// The milestone start it belongs to; marked as celebrated for this start.
    let start: Date
    /// What the body is doing by now (the newest recovery fact reached).
    let fact: String?
    let moneySaved: Decimal
    let cigarettesNotSmoked: Int
    /// The count was restarted after a slip: the screen adds a gentle line.
    let isRepeat: Bool

    var id: Milestone { milestone }
}

/// A line in the milestones list.
struct MilestoneRow: Equatable, Identifiable {
    enum State: Equatable {
        case reached(Date)
        case next(Date)
        case later
    }

    let milestone: Milestone
    let state: State

    var id: Milestone { milestone }
}
