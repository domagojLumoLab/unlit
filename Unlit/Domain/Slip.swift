import Foundation

enum Trigger: String, Codable, CaseIterable {
    case coffee, stress, alcohol, afterMeal, boredom, social, wakingUp, driving, workBreak, other

    /// The person's triggers, most frequent first: the ones picked in onboarding count once each,
    /// plus every entry in the preparation log and every slip. Ties keep the order of `allCases`.
    /// `other` says nothing to act on, so it is left out.
    static func top(chosen: [Trigger] = [], smokeLog: [SmokeLogEntry], slips: [Slip], limit: Int = 5) -> [Trigger] {
        let all = Array(Set(chosen)) + smokeLog.map(\.trigger) + slips.compactMap(\.trigger)
        let counts = Dictionary(grouping: all.filter { $0 != .other }, by: { $0 }).mapValues(\.count)
        return allCases
            .filter { counts[$0] != nil }
            .sorted { counts[$0, default: 0] > counts[$1, default: 0] }
            .prefix(limit)
            .map { $0 }
    }
}

struct Slip: Codable, Equatable {
    var id: UUID
    var date: Date
    var cigarettes: Int
    var trigger: Trigger?
}
