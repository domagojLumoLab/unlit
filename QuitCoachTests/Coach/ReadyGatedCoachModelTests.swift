import Testing
import Foundation
import Synchronization
@testable import QuitCoach

struct ReadyGatedCoachModelTests {
    @Test func notReady_serviceFallsBackWithoutTouchingModel() async {
        let base = ScriptedCoachModel(tokens: ["hello"])
        let ready = Mutex(false)
        let gated = ReadyGatedCoachModel(base: base, isReady: { ready.withLock { $0 } })
        let service = CoachService(
            model: gated, catalog: ContentCatalog(), filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE"
        )
        await service.prepare()
        var reply: CoachReply?
        for await event in service.run(.craving(userText: "I want a cigarette", history: [])) { if case .finished(let r) = event { reply = r } }
        #expect(reply?.source == .fallback)
        #expect(base.loadCalls == 0)
        #expect(base.streamCalls == 0)

        ready.withLock { $0 = true }
        reply = nil
        for await event in service.run(.craving(userText: "I want a cigarette", history: [])) { if case .finished(let r) = event { reply = r } }
        #expect(base.loadCalls == 1)
        #expect(reply?.source == .ai)
    }
}
