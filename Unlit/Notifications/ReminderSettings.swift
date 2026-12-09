import Foundation

/// The two daily reminder times, kept in `UserDefaults` (they are settings, not part of the quit profile).
/// Morning default 08:00, evening default 21:00. Only valid times are ever stored.
struct ReminderSettings: Sendable {
    // UserDefaults is documented as thread-safe but is not declared Sendable.
    private nonisolated(unsafe) let defaults: UserDefaults
    private static let morningKey = "ReminderSettings.morningMinutes"
    private static let eveningKey = "ReminderSettings.eveningMinutes"
    private static let milestonesKey = "ReminderSettings.milestonesOn"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var morningTime: DateComponents {
        read(Self.morningKey) ?? MorningMessageScheduler.defaultMorningTime
    }

    var eveningTime: DateComponents {
        read(Self.eveningKey) ?? MorningMessageScheduler.defaultEveningTime
    }

    /// Milestone notifications; on unless turned off in Settings. The in-app celebration ignores it.
    var milestonesOn: Bool { defaults.object(forKey: Self.milestonesKey) as? Bool ?? true }

    func setMilestonesOn(_ on: Bool) { defaults.set(on, forKey: Self.milestonesKey) }

    /// Returns `false` and stores nothing for an invalid time.
    @discardableResult
    func setMorningTime(_ time: DateComponents) -> Bool { write(time, key: Self.morningKey) }

    @discardableResult
    func setEveningTime(_ time: DateComponents) -> Bool { write(time, key: Self.eveningKey) }

    /// Hour 0 to 23 and minute 0 to 59, both present.
    static func isValid(_ time: DateComponents) -> Bool {
        guard let hour = time.hour, let minute = time.minute else { return false }
        return (0...23).contains(hour) && (0...59).contains(minute)
    }

    private func write(_ time: DateComponents, key: String) -> Bool {
        guard Self.isValid(time), let hour = time.hour, let minute = time.minute else { return false }
        defaults.set(hour * 60 + minute, forKey: key)
        return true
    }

    private func read(_ key: String) -> DateComponents? {
        guard let minutes = defaults.object(forKey: key) as? Int, (0..<24 * 60).contains(minutes) else { return nil }
        return DateComponents(hour: minutes / 60, minute: minutes % 60)
    }
}
