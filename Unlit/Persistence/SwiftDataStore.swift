import Foundation
import SwiftData

actor SwiftDataStore: ProfileStore, JournalStore, MessageStore {
    private let context: ModelContext

    init(inMemory: Bool) throws {
        let schema = Schema([
            ProfileRecord.self, SlipRecord.self, CheckInRecord.self,
            SmokeLogRecord.self, MorningMessageRecord.self,
        ])
        let config = ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: inMemory,
            // Journal data stays on the device: never synced, even if an iCloud entitlement appears.
            cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    // MARK: ProfileStore

    func load() throws -> QuitProfile? {
        guard let record = try context.fetch(FetchDescriptor<ProfileRecord>()).first else { return nil }
        return try JSONDecoder().decode(QuitProfile.self, from: record.data)
    }

    func save(_ profile: QuitProfile) throws {
        let data = try JSONEncoder().encode(profile)
        let existing = try context.fetch(FetchDescriptor<ProfileRecord>())
        if let first = existing.first {
            first.data = data
            existing.dropFirst().forEach(context.delete)
        } else {
            context.insert(ProfileRecord(data: data))
        }
        try context.save()
    }

    // MARK: JournalStore

    func slips() throws -> [Slip] {
        try context.fetch(FetchDescriptor<SlipRecord>(sortBy: [SortDescriptor(\.date)])).map(\.domain)
    }

    func add(_ slip: Slip) throws {
        context.insert(SlipRecord(slip))
        try context.save()
    }

    func remove(slipID: UUID) throws {
        let records = try context.fetch(FetchDescriptor<SlipRecord>(predicate: #Predicate { $0.id == slipID }))
        for record in records { context.delete(record) }
        try context.save()
    }

    func checkIns() throws -> [CheckIn] {
        try context.fetch(FetchDescriptor<CheckInRecord>(sortBy: [SortDescriptor(\.date)])).map(\.domain)
    }

    func add(_ checkIn: CheckIn) throws {
        context.insert(CheckInRecord(checkIn))
        try context.save()
    }

    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) throws {
        let start = day.start, end = day.end
        let stale = try context.fetch(FetchDescriptor<CheckInRecord>(
            predicate: #Predicate { $0.date >= start && $0.date < end }))
        stale.forEach(context.delete)
        context.insert(CheckInRecord(checkIn))
        do {
            try context.save()
        } catch {
            // Nothing half-done stays pending in the context.
            context.rollback()
            throw error
        }
    }

    func smokeLog() throws -> [SmokeLogEntry] {
        try context.fetch(FetchDescriptor<SmokeLogRecord>(sortBy: [SortDescriptor(\.date)])).map(\.domain)
    }

    func add(_ entry: SmokeLogEntry) throws {
        context.insert(SmokeLogRecord(entry))
        try context.save()
    }

    // MARK: MessageStore

    func messages(from: Date, to: Date) throws -> [MorningMessage] {
        let descriptor = FetchDescriptor<MorningMessageRecord>(
            predicate: #Predicate { $0.date >= from && $0.date <= to },
            sortBy: [SortDescriptor(\.date)])
        return try context.fetch(descriptor).map(\.domain)
    }

    func replaceMessages(_ messages: [MorningMessage]) throws {
        for message in messages {
            let day = message.date
            let stale = try context.fetch(FetchDescriptor<MorningMessageRecord>(
                predicate: #Predicate { $0.date == day }))
            stale.forEach(context.delete)
            context.insert(MorningMessageRecord(message))
        }
        try context.save()
    }
}
