import Foundation

/// Opens the persistent `SwiftDataStore` on first use and retries on every call until it opens.
/// A failure is never cached and never replaced by an in-memory store: callers see the error
/// (the app shows a storage-error screen) and the on-disk data stays untouched.
actor LazyStore: ProfileStore, JournalStore, MessageStore {
    private var opened: SwiftDataStore?
    private let open: @Sendable () throws -> SwiftDataStore

    init(open: @escaping @Sendable () throws -> SwiftDataStore = { try SwiftDataStore(inMemory: false) }) {
        self.open = open
    }

    private func store() throws -> SwiftDataStore {
        if let opened { return opened }
        let store = try open()
        opened = store
        return store
    }

    func load() async throws -> QuitProfile? { try await store().load() }
    func save(_ profile: QuitProfile) async throws { try await store().save(profile) }
    func slips() async throws -> [Slip] { try await store().slips() }
    func add(_ slip: Slip) async throws { try await store().add(slip) }
    func remove(slipID: UUID) async throws { try await store().remove(slipID: slipID) }
    func checkIns() async throws -> [CheckIn] { try await store().checkIns() }
    func add(_ checkIn: CheckIn) async throws { try await store().add(checkIn) }
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) async throws {
        try await store().replaceCheckIns(on: day, with: checkIn)
    }
    func smokeLog() async throws -> [SmokeLogEntry] { try await store().smokeLog() }
    func add(_ entry: SmokeLogEntry) async throws { try await store().add(entry) }
    func messages(from: Date, to: Date) async throws -> [MorningMessage] { try await store().messages(from: from, to: to) }
    func replaceMessages(_ messages: [MorningMessage]) async throws { try await store().replaceMessages(messages) }
}
