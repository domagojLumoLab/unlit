import Foundation
@testable import QuitCoach

/// Plain-actor fake of all three stores for view-model tests.
actor InMemoryStore: ProfileStore, JournalStore, MessageStore {
    private var profile: QuitProfile?
    private var slipList: [Slip] = []
    private var checkInList: [CheckIn] = []
    private var smokeList: [SmokeLogEntry] = []
    private var messageList: [MorningMessage] = []

    init(profile: QuitProfile? = nil) { self.profile = profile }

    func load() -> QuitProfile? { profile }
    func save(_ profile: QuitProfile) { self.profile = profile }

    func slips() -> [Slip] { slipList.sorted { $0.date < $1.date } }
    func add(_ slip: Slip) { slipList.append(slip) }
    func remove(slipID: UUID) { slipList.removeAll { $0.id == slipID } }
    func checkIns() -> [CheckIn] { checkInList.sorted { $0.date < $1.date } }
    func add(_ checkIn: CheckIn) { checkInList.append(checkIn) }
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) {
        checkInList.removeAll { day.contains($0.date) }
        checkInList.append(checkIn)
    }
    func smokeLog() -> [SmokeLogEntry] { smokeList.sorted { $0.date < $1.date } }
    func add(_ entry: SmokeLogEntry) { smokeList.append(entry) }

    func messages(from: Date, to: Date) -> [MorningMessage] {
        messageList.filter { $0.date >= from && $0.date <= to }.sorted { $0.date < $1.date }
    }

    func replaceMessages(_ messages: [MorningMessage]) {
        let days = Set(messages.map(\.date))
        messageList.removeAll { days.contains($0.date) }
        messageList.append(contentsOf: messages)
    }
}
