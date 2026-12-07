import Testing
import Foundation
import Synchronization
@testable import Unlit

struct MemoryGatedCoachModelTests {
    private static let gib = 1_073_741_824

    @Test func tooLittleMemory_neverLoadsAndServiceFallsBack() async {
        let base = ScriptedCoachModel(tokens: ["hello"])
        let gated = MemoryGatedCoachModel(base: base, availableBytes: { 2 * Self.gib })
        let service = CoachService(
            model: gated, catalog: ContentCatalog(), filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE"
        )
        await service.prepare()
        var reply: CoachReply?
        for await event in service.run(.craving(userText: "I want a cigarette", history: [])) {
            if case .finished(let r) = event { reply = r }
        }
        #expect(base.loadCalls == 0)
        #expect(base.streamCalls == 0)
        #expect(reply?.source == .fallback)
    }

    @Test func enoughMemory_loads() async throws {
        let base = ScriptedCoachModel(tokens: ["hello"])
        let gated = MemoryGatedCoachModel(base: base, availableBytes: { 4 * Self.gib })
        try await gated.load()
        #expect(base.loadCalls == 1)
    }

    @Test func noLimitReported_loads() async throws {
        // `os_proc_available_memory` returns 0 where there is no limit (simulator).
        let base = ScriptedCoachModel(tokens: ["hello"])
        let gated = MemoryGatedCoachModel(base: base, availableBytes: { 0 })
        try await gated.load()
        #expect(base.loadCalls == 1)
    }

    @Test func afterLoad_lowHeadroomDoesNotBlockLaterLoads() async throws {
        // Once the weights are in memory headroom is low, but `load()` is then a no-op on the base.
        let base = ScriptedCoachModel(tokens: ["hello"])
        let available = Mutex(4 * Self.gib)
        let gated = MemoryGatedCoachModel(base: base, availableBytes: { available.withLock { $0 } })
        try await gated.load()
        available.withLock { $0 = 1 * Self.gib }
        try await gated.load()
        #expect(base.loadCalls == 2)
    }
}
