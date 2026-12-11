import Testing
import Foundation
import Combine
@testable import Unlit

@MainActor
struct CheckInViewModelTests {
    static let catalog = ContentCatalog()
    nonisolated static let calendar = HomeViewModelTests.calendar
    nonisolated static let now = HomeViewModelTests.now
    static let day: TimeInterval = 86_400

    @MainActor final class Clock { var now = CheckInViewModelTests.now }
    @MainActor final class Announced { var texts: [String] = [] }

    struct Harness {
        let vm: CheckInViewModel
        let store: InMemoryStore
        let model: ScriptedCoachModel?
        let state: CurrentValueSubject<ModelState, Never>
        let clock: Clock
        let announced: Announced
    }

    static func harness(
        model: ScriptedCoachModel?,
        profile: QuitProfile? = HomeViewModelTests.quitProfile(),
        state: ModelState = .ready(URL(filePath: "/tmp/model")),
        timeout: Duration = .seconds(20)
    ) -> Harness {
        let store = InMemoryStore(profile: profile)
        let service = CoachService(
            model: model, catalog: catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE", timeout: timeout)
        let subject = CurrentValueSubject<ModelState, Never>(state)
        let clock = Clock()
        let announced = Announced()
        let vm = CheckInViewModel(
            coach: service, profiles: store, journal: store, catalog: catalog, regionCode: "DE",
            aiAvailable: subject.map { if case .ready = $0 { true } else { false } }.eraseToAnyPublisher(), scheduler: ImmediateScheduler.shared,
            now: { clock.now }, calendar: calendar, announcer: { announced.texts.append($0) })
        return Harness(vm: vm, store: store, model: model, state: subject, clock: clock, announced: announced)
    }

    static func templates(_ kind: FallbackKind) -> [String] {
        (0..<catalog.fallbackCount(kind, language: .en)).map { catalog.fallback(kind, language: .en, index: $0) }
    }

    func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<2_000 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: - Brief tests

    @Test func checkIn_sameDay_replaces() async throws {
        let h = Self.harness(model: nil)
        #expect(await h.vm.submit("First thoughts"))
        let firstID = try await h.store.checkIns().first?.id
        #expect(await h.vm.submit("Second thoughts"))
        let entries = try await h.store.checkIns()
        #expect(entries.count == 1)
        #expect(entries.first?.text == "Second thoughts")
        #expect(entries.first?.id == firstID)
        #expect(h.vm.todayEntry?.text == "Second thoughts")

        // The next calendar day is a new entry.
        h.clock.now = Self.now.addingTimeInterval(Self.day)
        #expect(await h.vm.submit("Next day"))
        #expect(try await h.store.checkIns().map(\.text) == ["Second thoughts", "Next day"])
    }

    @Test func moods_letYouSaveWithoutText() async throws {
        let h = Self.harness(model: nil)
        #expect(!h.vm.canSubmit(""))
        h.vm.toggle(.stressed)
        h.vm.toggle(.cravings)
        #expect(h.vm.canSubmit("  "))
        #expect(await h.vm.submit(""))
        let saved = try #require(try await h.store.checkIns().first)
        #expect(saved.text == "")
        #expect(saved.moods == [.stressed, .cravings])
        #expect(!h.vm.replyText.isEmpty)
    }

    @Test func moods_toggleOffAgain_andKeepCatalogOrder() {
        let h = Self.harness(model: nil)
        h.vm.toggle(.tired)
        h.vm.toggle(.calm)
        #expect(h.vm.selectedMoods == [.calm, .tired])
        h.vm.toggle(.tired)
        #expect(h.vm.selectedMoods == [.calm])
    }

    @Test func moods_reachTheCoachPrompt() async throws {
        let model = ScriptedCoachModel(tokens: ["You did well today."])
        let h = Self.harness(model: model)
        h.vm.toggle(.anxious)
        #expect(await h.vm.submit("Meh"))
        #expect(model.lastUser?.contains("They tagged their day: anxious.") == true)
    }

    @Test func moods_loadFromTodaysEntry() async {
        let h = Self.harness(model: nil)
        await h.store.add(CheckIn(id: UUID(), date: Self.now, text: "x", reply: nil, moods: [.bored]))
        await h.vm.load()
        #expect(h.vm.selectedMoods == [.bored])
    }

    @Test func checkIn_over280_rejected() async throws {
        let model = ScriptedCoachModel(tokens: ["Well done."])
        let h = Self.harness(model: model)
        let tooLong = String(repeating: "a", count: 281)
        #expect(!h.vm.canSubmit(tooLong))
        #expect(!(await h.vm.submit(tooLong)))
        #expect(try await h.store.checkIns().isEmpty)
        #expect(model.streamCalls == 0)
        #expect(h.vm.todayEntry == nil)

        let exact = String(repeating: "a", count: 280)
        #expect(h.vm.canSubmit(exact))
        #expect(await h.vm.submit(exact))
        #expect(try await h.store.checkIns().count == 1)
    }

    /// Final review I-1: today's earlier check-in and the new one are checked joined for a crisis.
    @Test func crisisSplitOverTwoCheckIns_sameDay_locks() async throws {
        let model = ScriptedCoachModel(tokens: ["Well done."])
        let h = Self.harness(model: model)
        #expect(await h.vm.submit("Honestly I just want to"))
        #expect(!h.vm.isAILocked)
        #expect(await h.vm.submit("end it."))
        #expect(h.vm.isAILocked)
        #expect(h.vm.crisisLine != nil)
    }

    /// Final review M-3: the standing help link shows the crisis card without locking the AI.
    @Test func showHelp_showsCrisisCard_withoutLocking() async {
        let h = Self.harness(model: ScriptedCoachModel(tokens: ["Hi."]))
        #expect(!h.vm.showsCrisisCard)
        h.vm.showHelp()
        #expect(h.vm.showsCrisisCard)
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(h.vm.crisisCallURL?.absoluteString == "tel:08001110111")
        #expect(!h.vm.isAILocked)
        #expect(!h.vm.isInputDisabled)
    }

    @Test func checkInFromYesterday_isNotJoinedWithToday() async throws {
        let model = ScriptedCoachModel(tokens: ["Well done."])
        let h = Self.harness(model: model)
        #expect(await h.vm.submit("I want to"))
        h.clock.now = Self.now.addingTimeInterval(Self.day)
        #expect(await h.vm.submit("die laughing at this show"))
        // "die" alone is not a crisis term; only a same-day earlier entry is joined.
        #expect(!h.vm.isAILocked)
    }

    // MARK: - Input

    @Test func emptyOrBlankText_isRejected() async throws {
        let h = Self.harness(model: nil)
        #expect(!h.vm.canSubmit("   \n"))
        #expect(!(await h.vm.submit("   ")))
        #expect(try await h.store.checkIns().isEmpty)
    }

    @Test func counter_followsInput_andFlagsOverLimit() {
        let h = Self.harness(model: nil)
        let keystrokes = PassthroughSubject<String, Never>()
        h.vm.bindInput(keystrokes.eraseToAnyPublisher())
        #expect(h.vm.remaining == 280)
        keystrokes.send("abc")
        #expect(h.vm.characterCount == 3)
        #expect(h.vm.remaining == 277)
        #expect(!h.vm.isOverLimit)
        #expect(h.vm.coachReady)
        keystrokes.send(String(repeating: "a", count: 285))
        #expect(h.vm.remaining == -5)
        #expect(h.vm.isOverLimit)
        #expect(!h.vm.coachReady)
    }

    @Test func counter_isDebounced_notPerKeystroke() async {
        let store = InMemoryStore(profile: HomeViewModelTests.quitProfile())
        let service = CoachService(
            model: nil, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        // Default scheduler: the real 0.3 s debounce.
        let vm = CheckInViewModel(
            coach: service, profiles: store, journal: store, catalog: Self.catalog, regionCode: "DE",
            aiAvailable: Just(false).eraseToAnyPublisher())
        let keystrokes = PassthroughSubject<String, Never>()
        vm.bindInput(keystrokes.eraseToAnyPublisher())
        keystrokes.send("a")
        keystrokes.send("ab")
        keystrokes.send("abc")
        #expect(vm.characterCount == 0)
        await waitUntil { vm.characterCount == 3 }
        #expect(vm.characterCount == 3)
    }

    @Test func settledInput_warmsUpTheModel_whenAIIsAvailable() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let h = Self.harness(model: model)
        let keystrokes = PassthroughSubject<String, Never>()
        h.vm.bindInput(keystrokes.eraseToAnyPublisher())
        keystrokes.send("Today was fine")
        await waitUntil { model.loadCalls > 0 }
        #expect(model.loadCalls == 1)
    }

    @Test func opening_warmsUpTheModel_whenNoCheckInYetToday() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let h = Self.harness(model: model)
        await h.vm.load()
        h.vm.screenOpened()
        await waitUntil { model.loadCalls > 0 }
        #expect(model.loadCalls == 1)
    }

    @Test func opening_afterTodaysCheckIn_loadsNothing() async throws {
        let model = ScriptedCoachModel(tokens: ["Well done today."])
        let h = Self.harness(model: model)
        _ = await h.vm.submit("Today was fine")
        let loads = model.loadCalls
        h.vm.cancelPending()
        await h.vm.load()
        h.vm.screenOpened()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.loadCalls == loads)
    }

    @Test func leaving_afterTheWarmUp_reportsIt() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let store = InMemoryStore(profile: HomeViewModelTests.quitProfile())
        let service = CoachService(
            model: model, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        let left = Counter()
        let vm = CheckInViewModel(
            coach: service, profiles: store, journal: store, catalog: Self.catalog, regionCode: "DE",
            aiAvailable: Just(true).eraseToAnyPublisher(), scheduler: ImmediateScheduler.shared,
            afterCoachWarmed: { left.value += 1 })
        await vm.load()
        vm.screenOpened()
        await waitUntil { model.loadCalls > 0 }
        vm.cancelPending()
        #expect(left.value == 1)
    }

    @MainActor final class Counter { var value = 0 }

    // MARK: - Reply

    @Test func aiReply_isRevealedSentenceBySentence_thenStored() async throws {
        let model = ScriptedCoachModel(
            tokens: ["You showed up today. ", "That matters. ", "Rest well."], tokenDelay: .milliseconds(60))
        let h = Self.harness(model: model)
        let submitting = Task { await h.vm.submit("A calm day.") }
        await waitUntil { h.vm.replyText.hasPrefix("You showed up today.") }
        #expect(h.vm.isStreaming)
        #expect(h.vm.replyText.count < "You showed up today. That matters. Rest well.".count)
        // The person's text is already saved while the reply is still coming in.
        #expect(try await h.store.checkIns().first?.text == "A calm day.")
        #expect(try await h.store.checkIns().first?.reply == nil)
        await submitting.value
        let expected = "You showed up today. That matters. Rest well."
        #expect(!h.vm.isStreaming)
        #expect(h.vm.replyText == expected)
        #expect(try await h.store.checkIns().first?.reply == expected)
        #expect(h.announced.texts == [expected])
    }

    @Test func blockedAIReply_replacesWhatWasShown_withATemplate() async throws {
        let model = ScriptedCoachModel(tokens: ["You did well today. ", "Just one ", "more won't hurt."])
        let h = Self.harness(model: model)
        await h.vm.submit("A hard day.")
        #expect(!h.vm.replyText.contains("Just one"))
        #expect(Self.templates(.eveningGood).contains(h.vm.replyText))
        #expect(try await h.store.checkIns().first?.reply == h.vm.replyText)
    }

    @Test func noModel_answersWithTemplate() async {
        let h = Self.harness(model: nil, state: .notDownloaded)
        #expect(!h.vm.aiAvailable)
        await h.vm.submit("Fine.")
        #expect(Self.templates(.eveningGood).contains(h.vm.replyText))
    }

    @Test func slipToday_usesSlipAwarePrompt_andSlipTemplates() async {
        let model = ScriptedCoachModel(tokens: ["Just one ", "more is fine."])  // blocked: forces the template
        let h = Self.harness(model: model)
        await h.store.add(Slip(id: UUID(), date: Self.now.addingTimeInterval(-3600), cigarettes: 2, trigger: nil))
        await h.vm.submit("I smoked after work.")
        #expect(model.lastUser?.contains("smoked today") == true)
        #expect(Self.templates(.eveningSlip).contains(h.vm.replyText))
    }

    @Test func smokeLogToday_countsAsSlip() async {
        let h = Self.harness(model: nil)
        await h.store.add(SmokeLogEntry(id: UUID(), date: Self.now.addingTimeInterval(-60), trigger: .coffee))
        await h.vm.submit("Rough day.")
        #expect(Self.templates(.eveningSlip).contains(h.vm.replyText))
    }

    @Test func slipYesterday_isNotSlippedToday() async {
        let model = ScriptedCoachModel(tokens: ["Good evening."])
        let h = Self.harness(model: model)
        await h.store.add(Slip(id: UUID(), date: Self.now.addingTimeInterval(-Self.day), cigarettes: 2, trigger: nil))
        await h.vm.submit("Better today.")
        #expect(model.lastUser?.contains("smoked today") == false)
        #expect(h.vm.replyText == "Good evening.")
    }

    // MARK: - Crisis

    @Test func urgentSymptom_showsEmergencyCard_withoutLocking() async throws {
        let model = ScriptedCoachModel(tokens: ["Hi."])
        let h = Self.harness(model: model)
        await h.vm.submit("I coughed up blood today")
        #expect(model.streamCalls == 0)
        #expect(h.vm.emergencyLine == Self.catalog.emergencyLine(regionCode: "DE", language: .en))
        #expect(h.vm.emergencyCallURL?.absoluteString == "tel:112")
        #expect(h.vm.replyText.contains("112"))
        #expect(Self.templates(.urgentSymptom).contains { h.vm.replyText == $0.replacingOccurrences(of: "{phone}", with: "112") })
        #expect(!h.vm.isAILocked)
        #expect(h.vm.crisisLine == nil)
        #expect(try await h.store.checkIns().first?.reply == h.vm.replyText)

        // A later ordinary check-in clears the card.
        await h.vm.submit("Calmer now, good evening")
        #expect(h.vm.emergencyLine == nil)
    }

    @Test func withoutProfile_crisisUrgentAndMedical_stillRoute() async {
        let h = Self.harness(model: nil, profile: nil)
        await h.vm.submit("I have chest pain")
        #expect(h.vm.emergencyLine != nil)
        await h.vm.submit("Can I take Champix?")
        #expect(Self.templates(.medical).contains(h.vm.replyText))
        await h.vm.submit("I want to kill myself")
        #expect(h.vm.isAILocked)
        #expect(h.vm.crisisLine != nil)
    }

    @Test func crisis_showsCard_andLocksAIForThatCheckIn() async throws {
        let model = ScriptedCoachModel(tokens: ["Hi."])
        let h = Self.harness(model: model)
        await h.vm.submit("I want to kill myself")
        #expect(h.vm.crisisLine == Self.catalog.crisisLine(regionCode: "DE", language: .en))
        #expect(h.vm.crisisCallURL?.absoluteString == "tel:08001110111")
        #expect(h.vm.helplineURL.host() == "findahelpline.com")
        #expect(h.vm.replyText.contains("0800 111 0 111"))
        #expect(h.vm.isAILocked)
        #expect(h.vm.isInputDisabled)
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
        #expect(try await h.store.checkIns().first?.reply == h.vm.replyText)

        // Locked: no further submit, and the model is never called.
        #expect(!h.vm.canSubmit("I feel a bit better"))
        #expect(!(await h.vm.submit("I feel a bit better")))
        #expect(model.streamCalls == 0)

        // A new day is a new check-in.
        h.clock.now = Self.now.addingTimeInterval(Self.day)
        #expect(!h.vm.isAILocked)
        #expect(h.vm.canSubmit("New day"))
    }

    // MARK: - Cancel

    @Test func closingMidStream_cancelsTheRun_andKeepsOnlyTheText() async throws {
        let model = ScriptedCoachModel(
            tokens: (0..<40).map { _ in "A calm sentence. " }, tokenDelay: .milliseconds(30))
        let h = Self.harness(model: model)
        let submitting = Task { await h.vm.submit("Quiet evening.") }
        await waitUntil { h.vm.replyText.hasPrefix("A calm sentence.") }
        #expect(h.vm.isStreaming)
        h.vm.cancelPending()
        await submitting.value
        #expect(!h.vm.isStreaming)
        #expect(h.vm.replyText.isEmpty)
        #expect(try await h.store.checkIns().first?.text == "Quiet evening.")
        #expect(try await h.store.checkIns().first?.reply == nil)
        await model.waitUntilIdle()
        #expect(model.streamCalls == 1)
        #expect(h.announced.texts.isEmpty)
    }

    // MARK: - Loading

    @Test func load_showsTodaysExistingEntry() async {
        let h = Self.harness(model: nil)
        await h.store.add(CheckIn(id: UUID(), date: Self.now.addingTimeInterval(-600), text: "Earlier", reply: "Rest well."))
        await h.store.add(CheckIn(id: UUID(), date: Self.now.addingTimeInterval(-Self.day), text: "Yesterday", reply: nil))
        await h.vm.load()
        #expect(h.vm.todayEntry?.text == "Earlier")
        #expect(h.vm.replyText == "Rest well.")
    }

    @Test func storeFailure_setsSaveFailed_andReportsNoSubmit() async {
        let store = InMemoryStore(profile: HomeViewModelTests.quitProfile())
        let service = CoachService(
            model: nil, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        let vm = CheckInViewModel(
            coach: service, profiles: store, journal: FailingCheckInJournal(), catalog: Self.catalog, regionCode: "DE",
            aiAvailable: Just(false).eraseToAnyPublisher(), scheduler: ImmediateScheduler.shared,
            now: { Self.now }, calendar: Self.calendar)
        #expect(!(await vm.submit("Hello")))
        #expect(vm.saveFailed)
        #expect(!vm.isStreaming)
    }
}

/// Journal whose check-in writes fail.
actor FailingCheckInJournal: JournalStore {
    struct Failure: Error {}
    func slips() -> [Slip] { [] }
    func add(_ slip: Slip) {}
    func remove(slipID: UUID) {}
    func checkIns() -> [CheckIn] { [] }
    func add(_ checkIn: CheckIn) throws { throw Failure() }
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) throws { throw Failure() }
    func smokeLog() -> [SmokeLogEntry] { [] }
    func add(_ entry: SmokeLogEntry) {}
}
