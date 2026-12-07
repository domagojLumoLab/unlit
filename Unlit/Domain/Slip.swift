import Foundation

enum Trigger: String, Codable, CaseIterable {
    case coffee, stress, alcohol, afterMeal, boredom, social, other

    /// The person's most frequent triggers, from the preparation log and from slips, most frequent
    /// first; ties keep the order of `allCases`. `other` says nothing to act on, so it is left out.
    static func top(smokeLog: [SmokeLogEntry], slips: [Slip], limit: Int = 3) -> [Trigger] {
        let all = smokeLog.map(\.trigger) + slips.compactMap(\.trigger)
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
