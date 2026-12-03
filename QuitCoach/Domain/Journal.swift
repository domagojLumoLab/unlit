import Foundation

struct CheckIn: Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var text: String
    var reply: String?
}

struct SmokeLogEntry: Codable, Equatable, Sendable {
    var id: UUID
    var date: Date
    var trigger: Trigger
}

struct MorningMessage: Codable, Equatable, Sendable {
    /// Start of day.
    var date: Date
    var text: String
    var isAIGenerated: Bool
}
