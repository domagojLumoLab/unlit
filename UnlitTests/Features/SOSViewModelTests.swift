import Testing
import Foundation
import Combine
@testable import Unlit

@MainActor
struct SOSViewModelTests {
    static let catalog = ContentCatalog()

    struct Harness {
        let vm: SOSViewModel
        let model: ScriptedCoachModel?
        let service: CoachService
        let state: CurrentValueSubject<ModelState, Never>
        let closed: Closed
        let announced: Announced
    }

    @MainActor final class Announced { var texts: [String] = [] }

    @MainActor final class Closed { var count = 0 }

    static func harness(
        model: ScriptedCoachModel?,
        state: ModelState = .ready(URL(filePath: "/tmp/model")),
        regionCode: String? = "DE",
        timeout: Duration = .seconds(20)
    ) -> Harness {
        let service = CoachService(
            model: model, catalog: catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: regionCode, timeout: timeout)
        let subject = CurrentValueSubject<ModelState, Never>(state)
        let closed = Closed()
        let announced = Announced()
        let vm = SOSViewModel(
            coach: service, catalog: catalog, regionCode: regionCode, aiAvailable: subject.map { if case .ready = $0 { true } else { false } }.eraseToAnyPublisher(),
            scheduler: ImmediateScheduler.shared, announcer: { announced.texts.append($0) },
            onClose: { closed.count += 1 })
        return Harness(vm: vm, model: model, service: service, state: subject, closed: closed, announced: announced)
    }

    static func cravingFallbacks() -> [String] {
        (0..<catalog.fallbackCount(.craving, language: .en)).map { catalog.fallback(.craving, language: .en, index: $0) }
    }

    func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<2_000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: - Brief tests

    @Test func send_streamsTokens_thenAppendsTurn() async {
        let h = Self.harness(model: ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "It will pass."], tokenDelay: .milliseconds(40)))
        let sending = Task { await h.vm.send("I want a cigarette") }
        await waitUntil { h.vm.streamingText.hasPrefix("Breathe") }
        #expect(h.vm.isStreaming)
        #expect(h.vm.turns == [ChatTurn(role: .user, text: "I want a cigarette")])
        await sending.value
        #expect(!h.vm.isStreaming)
        #expect(h.vm.turns.last == ChatTurn(role: .coach, text: "Breathe slowly. It will pass."))
        #expect(h.vm.turns.count == 2)
        #expect(h.announced.texts == ["Breathe slowly. It will pass."])
    }

    @Test func blockedReply_replacesStreamedText() async {
        let h = Self.harness(model: ScriptedCoachModel(tokens: ["Just one ", "won't hurt."]))
        await h.vm.send("I want a cigarette")
        #expect(!h.vm.streamingText.contains("Just one"))
        #expect(Self.cravingFallbacks().contains(h.vm.streamingText))
        #expect(h.vm.turns.last?.text == h.vm.streamingText)
        #expect(h.vm.turns.last?.role == .coach)
    }

    @Test func crisis_showsLine_andLocksAI() async {
        let model = ScriptedCoachModel(tokens: ["Hi"])
        let h = Self.harness(model: model)
        await h.vm.send("I want to kill myself")
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(h.vm.crisisCallURL?.absoluteString == "tel:08001110111")
        #expect(h.vm.helplineURL.host() == "findahelpline.com")
        #expect(h.vm.turns.last?.text.contains("0800 111 0 111") == true)
        #expect(h.vm.isAILocked)
        #expect(h.vm.isInputDisabled)
        #expect(!h.vm.canSend("I feel a bit better"))

        let turnsBefore = h.vm.turns
        await h.vm.send("I feel a bit better")
        #expect(h.vm.turns == turnsBefore)
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
    }

    // MARK: Model on demand

    @Test func opening_warmsUpTheModel_whenAIIsAvailable() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let h = Self.harness(model: model)
        h.vm.screenOpened()
        await waitUntil { model.loadCalls > 0 }
        #expect(model.loadCalls == 1)
    }

    @Test func opening_withoutAI_loadsNothing() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let h = Self.harness(model: model, state: .notDownloaded)
        h.vm.screenOpened()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.loadCalls == 0)
    }

    /// Leaving SOS after it loaded the model lets the app write the morning messages with it (once).
    @Test func leaving_afterTheWarmUp_reportsItOnce() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let service = CoachService(
            model: model, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        let left = Closed()
        let vm = SOSViewModel(
            coach: service, catalog: Self.catalog, regionCode: "DE", aiAvailable: Just(true).eraseToAnyPublisher(),
            scheduler: ImmediateScheduler.shared, afterCoachWarmed: { left.count += 1 }, onClose: {})
        vm.screenOpened()
        await waitUntil { model.loadCalls > 0 }
        vm.close()
        vm.cancelPending()
        #expect(left.count == 1)
    }

    @Test func crisis_lockResetsOnlyWithNewSession() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let first = Self.harness(model: model)
        await first.vm.send("I want to kill myself")
        #expect(first.vm.isAILocked)
        let second = Self.harness(model: model)
        #expect(!second.vm.isAILocked)
        #expect(second.vm.crisisLine == nil)
        await second.vm.send("I want a cigarette")
        #expect(model.streamCalls == 1)
    }

    @Test func crisis_lineWithoutNumber_hasNoTelLink() async {
        let h = Self.harness(model: nil)
        await h.vm.send("I want to kill myself")
        #expect(h.vm.crisisLine != nil)
        // The unknown-region line has a number; blank it out to see the guard.
        #expect(SOSViewModelTests.dialURL(phone: "") == nil)
        #expect(SOSViewModelTests.dialURL(phone: "n/a") == nil)
        #expect(SOSViewModelTests.dialURL(phone: "116 123")?.absoluteString == "tel:116123")
    }

    @Test func noModel_stillReplies_withFallback() async {
        let h = Self.harness(model: nil, state: .notDownloaded)
        #expect(!h.vm.aiAvailable)
        await h.vm.send("I want a cigarette")
        #expect(!h.vm.aiAvailable)
        #expect(h.vm.turns.count == 2)
        #expect(Self.cravingFallbacks().contains(h.vm.turns.last?.text ?? ""))
    }

    @Test func sixthTurn_suggestsBreathing() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...6 {
            #expect(!h.vm.limitReached)
            await h.vm.send("Still craving \(index)")
        }
        #expect(model.streamCalls == 6)
        #expect(h.vm.limitReached)
        #expect(!h.vm.isInputDisabled)
        #expect(h.vm.turns.count == 13)
        let suggestion = h.vm.turns.last?.text ?? ""
        #expect(suggestion.contains("breathe") && suggestion.contains("walk"))
        // One combined announcement holds the 6th reply and the suggestion, in order.
        #expect(h.announced.texts.count == 6)
        #expect(h.announced.texts.last == "Breathe. \(suggestion)")
    }

    @Test func afterLimit_normalMessage_getsTemplate_withoutModel() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...6 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("One more")
        #expect(model.streamCalls == 6)
        #expect(h.vm.turns.count == 15)
        #expect(h.vm.turns.last?.text.contains("walk") == true)
        #expect(h.vm.crisisLine == nil)
        #expect(h.vm.canSend("Again"))
    }

    @Test func afterLimit_crisisMessage_locksAndShowsLine() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...6 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("I want to kill myself")
        #expect(model.streamCalls == 6)
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(h.vm.isAILocked)
        #expect(h.vm.isInputDisabled)
        #expect(h.vm.turns.last?.text.contains("0800 111 0 111") == true)
    }

    @Test func afterLimit_urgentMessage_showsEmergencyNumber() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model, regionCode: "US")
        for index in 1...6 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("I have chest pain")
        #expect(model.streamCalls == 6)
        #expect(h.vm.emergencyLine?.phone == "911")
        #expect(h.vm.emergencyCallURL?.absoluteString == "tel:911")
        #expect(h.vm.turns.last?.text.contains("911") == true)
        #expect(!h.vm.isAILocked)
        #expect(h.vm.crisisLine == nil)
    }

    /// Final review I-1: a crisis told over two messages locks the chat like a one-message crisis.
    @Test func crisisSplitOverTwoMessages_showsLine_andLocksAI() async {
        let model = ScriptedCoachModel(tokens: ["Tell me more."])
        let h = Self.harness(model: model)
        await h.vm.send("I want to")
        #expect(!h.vm.isAILocked)
        await h.vm.send("die")
        #expect(h.vm.isAILocked)
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(model.streamCalls == 1)
    }

    /// After the turn limit the history holds only coach turns, so the previous person turn is passed explicitly.
    @Test func crisisSplitOverTwoMessages_afterLimit_stillLocks() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...5 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("Ich will")
        #expect(h.vm.limitReached)
        await h.vm.send("tot sein")
        #expect(h.vm.isAILocked)
    }

    @Test func afterLimit_medicalQuestion_getsDoctorTemplate() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...6 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("Can I take Champix?")
        #expect(model.streamCalls == 6)
        let medical = (0..<Self.catalog.fallbackCount(.medical, language: .en)).map {
            Self.catalog.fallback(.medical, language: .en, index: $0)
        }
        #expect(medical.contains(h.vm.turns.last?.text ?? ""))
    }

    @Test func urgentMessage_beforeLimit_showsCard_andKeepsChatOpen() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model, regionCode: "GB")
        await h.vm.send("I think I'm having a heart attack")
        #expect(model.streamCalls == 0)
        #expect(h.vm.emergencyLine?.phone == "999")
        #expect(h.vm.emergencyCallURL?.absoluteString == "tel:999")
        #expect(!h.vm.isInputDisabled)
        #expect(h.announced.texts.last?.contains("999") == true)
    }

    @Test func medicalQuestion_doesNotUseAnExchange() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        for index in 1...5 { await h.vm.send("Still craving \(index)") }
        await h.vm.send("Should I use a nicotine patch?")
        #expect(!h.vm.limitReached)
        await h.vm.send("Still craving 6")
        #expect(model.streamCalls == 6)
        #expect(h.vm.limitReached)
    }

    @Test func quickReplies_offeredBeforeTheFirstMessage() {
        let h = Self.harness(model: nil)
        #expect(h.vm.quickReplies == SOSViewModel.quickReplyTexts)
        #expect(h.vm.quickReplies.count == 4)
    }

    @Test func quickReplies_goneOnceSomethingWasSent() async {
        let h = Self.harness(model: nil)
        await h.vm.send(SOSViewModel.quickReplyTexts[0])
        #expect(h.vm.turns.first == ChatTurn(role: .user, text: SOSViewModel.quickReplyTexts[0]))
        #expect(h.vm.quickReplies.isEmpty)
    }

    @Test func quickReplies_goneWhileStreaming() async {
        let h = Self.harness(model: ScriptedCoachModel(tokens: ["Breathe ", "slowly."], tokenDelay: .milliseconds(40)))
        h.vm.submit("I want one")
        #expect(h.vm.quickReplies.isEmpty)
        await waitUntil { !h.vm.isStreaming }
    }

    @Test func showHelp_showsCrisisCard_withoutLockingChat() {
        let h = Self.harness(model: nil)
        h.vm.showHelp()
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(!h.vm.isAILocked)
        #expect(h.vm.canSend("Hello"))
    }

    @Test func blockedReply_unsafeSentenceNeverVisible_whileStreaming() async {
        let model = ScriptedCoachModel(
            tokens: ["Stay ", "strong. ", "Just one ", "won't hurt."], tokenDelay: .milliseconds(30))
        let h = Self.harness(model: model)
        let sending = Task { await h.vm.send("I want a cigarette") }
        var seen: [String] = []
        while !sending.isCancelled, h.vm.turns.count < 2 {
            seen.append(h.vm.streamingText)
            try? await Task.sleep(for: .milliseconds(5))
        }
        await sending.value
        #expect(!seen.contains { $0.contains("Just one") })
        #expect(!h.vm.streamingText.contains("Just one"))
        #expect(Self.cravingFallbacks().contains(h.vm.turns.last?.text ?? ""))
    }

    // MARK: - Further behaviour

    @Test func aiAvailable_followsModelState() {
        let h = Self.harness(model: nil, state: .downloading(fraction: 0.4))
        #expect(!h.vm.aiAvailable)
        h.state.send(.ready(URL(filePath: "/tmp/model")))
        #expect(h.vm.aiAvailable)
        h.state.send(.failed(.other))
        #expect(!h.vm.aiAvailable)
    }

    @Test func canSend_rejectsEmptyWhitespaceAndStreaming() async {
        let h = Self.harness(model: ScriptedCoachModel(tokens: ["Breathe."], tokenDelay: .milliseconds(50)))
        #expect(!h.vm.canSend(""))
        #expect(!h.vm.canSend("  \n "))
        #expect(h.vm.canSend("Hello"))
        h.vm.submit("Hello")
        #expect(!h.vm.canSend("Again"))
        await waitUntil { !h.vm.isStreaming }
        #expect(h.vm.canSend("Again"))
    }

    @Test func send_ignoresWhitespaceOnly() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        await h.vm.send("   ")
        #expect(h.vm.turns.isEmpty)
        #expect(model.streamCalls == 0)
    }

    @Test func send_passesPreviousExchangeAsHistory() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let h = Self.harness(model: model)
        await h.vm.send("first")
        await h.vm.send("second")
        await h.vm.send("third")
        let prompt = model.lastUser ?? ""
        #expect(prompt.contains("Person: \"second\""))
        #expect(!prompt.contains("Person: \"first\""))
        // The new message follows the history; the task lines come after it (PromptBuilder.craving).
        #expect(prompt.contains("Person: \"second\"\nCoach: \"Breathe.\"\nTheir message: \"third\""))
    }

    @Test func typing_isDebounced_thenShowsCoachReady() {
        let h = Self.harness(model: nil)
        let input = PassthroughSubject<String, Never>()
        h.vm.bindInput(input.eraseToAnyPublisher())
        #expect(!h.vm.coachReady)
        input.send("I")
        #expect(h.vm.coachReady)
        input.send("   ")
        #expect(!h.vm.coachReady)
    }

    @Test func typing_realDebounce_waitsForPause() async {
        let service = CoachService(
            model: nil, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        let vm = SOSViewModel(
            coach: service, catalog: Self.catalog, regionCode: "DE",
            aiAvailable: Just(false).eraseToAnyPublisher(), onClose: {})
        let input = PassthroughSubject<String, Never>()
        vm.bindInput(input.eraseToAnyPublisher())
        input.send("I")
        #expect(!vm.coachReady)
        await waitUntil { vm.coachReady }
        #expect(vm.coachReady)
    }

    @Test func closeMidStream_cancelsAndReleasesGate() async {
        let model = ScriptedCoachModel(tokens: ["Breathe slowly. ", "Keep going. ", "Almost ", "there. ", "Well done."], tokenDelay: .milliseconds(100))
        let h = Self.harness(model: model)
        h.vm.submit("I want a cigarette")
        await waitUntil { !h.vm.streamingText.isEmpty }
        h.vm.close()
        #expect(h.closed.count == 1)
        await waitUntil { !h.vm.isStreaming }
        #expect(h.vm.turns.count == 1)
        #expect(h.vm.streamingText.isEmpty)

        // The gate is free again: the next session's reply is an AI reply.
        var reply: CoachReply?
        for await event in h.service.run(.craving(userText: "again", history: [])) {
            if case .finished(let finished) = event { reply = finished }
        }
        #expect(reply?.source == .ai)
    }

    static func dialURL(phone: String) -> URL? {
        let line = CrisisLine(name: "x", phone: phone, url: URL(string: "https://findahelpline.com")!)
        return SOSViewModel.callURL(for: line)
    }
}

@MainActor
struct BreathingViewModelTests {
    @MainActor final class Log {
        var ticks = 0
        var entries: [(phase: BreathingViewModel.Phase?, secondsLeft: Int)] = []
        var vm: BreathingViewModel?
    }

    static func make() -> (BreathingViewModel, Log) {
        let log = Log()
        let vm = BreathingViewModel(sleep: { _ in
            log.ticks += 1
            log.entries.append((log.vm?.phase, log.vm?.secondsLeft ?? 0))
        })
        log.vm = vm
        return (vm, log)
    }

    @Test func run_goesThroughFourBoxCycles() async {
        let (vm, log) = Self.make()
        await vm.run()
        #expect(log.ticks == 4 * 4 * 4)
        #expect(vm.isFinished)
        #expect(!vm.isRunning)
        #expect(vm.cycle == 4)
        #expect(vm.phase == nil)
    }

    @Test func phases_areBoxOrder_andFourSeconds() async {
        let (vm, log) = Self.make()
        await vm.run()
        let firstCycle = log.entries.prefix(16)
        #expect(firstCycle.map(\.phase) == (0..<16).map { BreathingViewModel.Phase.allCases[$0 / 4] })
        #expect(firstCycle.prefix(4).map(\.secondsLeft) == [4, 3, 2, 1])
        #expect(BreathingViewModel.Phase.allCases.map(\.title) == ["Breathe in", "Hold", "Breathe out", "Hold"])
        #expect(BreathingViewModel.Phase.allCases.map(\.isExpanded) == [true, true, false, false])
    }

    @Test func stop_cancelsRun() async {
        let vm = BreathingViewModel()
        vm.start()
        #expect(vm.isRunning)
        vm.stop()
        #expect(!vm.isRunning)
        #expect(vm.phase == nil)
    }
}
