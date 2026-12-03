import Foundation

protocol ProfileStore: Sendable {
    func load() async throws -> QuitProfile?
    func save(_ profile: QuitProfile) async throws
}

protocol JournalStore: Sendable {
    func slips() async throws -> [Slip]
    func add(_ slip: Slip) async throws
    /// Removes a slip that was saved but could not be completed (its profile save failed).
    func remove(slipID: UUID) async throws
    func checkIns() async throws -> [CheckIn]
    func add(_ checkIn: CheckIn) async throws
    /// Saves `checkIn` as the only check-in dated inside `day`: any earlier one of that day is removed
    /// in the same save (one check-in per calendar day).
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) async throws
    func smokeLog() async throws -> [SmokeLogEntry]
    func add(_ entry: SmokeLogEntry) async throws
}

protocol MessageStore: Sendable {
    func messages(from: Date, to: Date) async throws -> [MorningMessage]
    /// Replaces stored messages for the same day as each incoming one; other days are kept.
    func replaceMessages(_ messages: [MorningMessage]) async throws
}
