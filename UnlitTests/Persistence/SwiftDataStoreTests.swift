import Foundation
import Testing
@testable import Unlit

struct SwiftDataStoreTests {
    @Test func profile_roundTrip() async throws {
        let store = try SwiftDataStore(inMemory: true)
        #expect(try await store.load() == nil)
        let profile = QuitProfile(
            phase: .preparing(quitDate: Date(timeIntervalSince1970: 1_800_000_000)),
            streakStart: Date(timeIntervalSince1970: 1_700_000_000),
            cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: Decimal(string: "5.40")!,
            currencyCode: "EUR", reasons: ["djeca", "zdravlje"], relapseMode: .continueAndLog,
            bankedSavings: Decimal(string: "12.35")!,
            savingsAccrualStart: Date(timeIntervalSince1970: 1_750_000_000))
        try await store.save(profile)
        #expect(try await store.load() == profile)
        var updated = profile
        updated.phase = .quit
        try await store.save(updated)
        #expect(try await store.load() == updated)
    }

    @Test func slips_sortedByDate() async throws {
        let store = try SwiftDataStore(inMemory: true)
        let late = Slip(id: UUID(), date: Date(timeIntervalSince1970: 2000), cigarettes: 1, trigger: .stress)
        let early = Slip(id: UUID(), date: Date(timeIntervalSince1970: 1000), cigarettes: 2, trigger: nil)
        try await store.add(late)
        try await store.add(early)
        #expect(try await store.slips() == [early, late])
    }

    @Test func checkInsAndSmokeLog_sortedByDate() async throws {
        let store = try SwiftDataStore(inMemory: true)
        let c2 = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 2000), text: "b", reply: "r")
        let c1 = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 1000), text: "a", reply: nil)
        try await store.add(c2); try await store.add(c1)
        #expect(try await store.checkIns() == [c1, c2])
        let s2 = SmokeLogEntry(id: UUID(), date: Date(timeIntervalSince1970: 2000), trigger: .coffee)
        let s1 = SmokeLogEntry(id: UUID(), date: Date(timeIntervalSince1970: 1000), trigger: .social)
        try await store.add(s2); try await store.add(s1)
        #expect(try await store.smokeLog() == [s1, s2])
    }

    @Test func replaceMessages_overwritesSameDay() async throws {
        let store = try SwiftDataStore(inMemory: true)
        let day1 = Date(timeIntervalSince1970: 86_400)
        let day2 = Date(timeIntervalSince1970: 2 * 86_400)
        try await store.replaceMessages([
            MorningMessage(date: day1, text: "old1", isAIGenerated: false),
            MorningMessage(date: day2, text: "old2", isAIGenerated: false),
        ])
        let new1 = MorningMessage(date: day1, text: "new1", isAIGenerated: true)
        try await store.replaceMessages([new1])
        let all = try await store.messages(from: day1, to: day2)
        #expect(all == [new1, MorningMessage(date: day2, text: "old2", isAIGenerated: false)])
        #expect(try await store.messages(from: day2, to: day2).count == 1)
    }

    @Test func replaceCheckIns_replacesOnlyThatDay() async throws {
        let store = try SwiftDataStore(inMemory: true)
        let day = DateInterval(start: Date(timeIntervalSince1970: 86_400), duration: 86_400)
        let other = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 10), text: "other day", reply: nil)
        let first = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 86_400 + 100), text: "first", reply: nil)
        let second = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 86_400 + 200), text: "second", reply: "r")
        try await store.add(other)
        try await store.replaceCheckIns(on: day, with: first)
        try await store.replaceCheckIns(on: day, with: second)
        #expect(try await store.checkIns() == [other, second])
    }

    @Test func checkIn_keepsItsMoods() async throws {
        let store = try SwiftDataStore(inMemory: true)
        let entry = CheckIn(id: UUID(), date: Date(timeIntervalSince1970: 1000), text: "", reply: nil, moods: [.tired, .proud])
        try await store.add(entry)
        #expect(try await store.checkIns().first?.moods == [.tired, .proud])
    }
}
