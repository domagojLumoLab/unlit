import Testing
import Foundation
import Synchronization
@testable import QuitCoach

struct CoachServiceTests {
    static let catalog = ContentCatalog()

    func service(
        _ model: CoachModel?,
        language: AppLanguage = .en,
        regionCode: String? = "DE",
        timeout: Duration = .seconds(20)
    ) -> CoachService {
        CoachService(
            model: model,
            catalog: Self.catalog,
            filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector,
            language: language,
            regionCode: regionCode,
            timeout: timeout
        )
    }

    func collect(_ stream: AsyncStream<CoachEvent>) async -> (tokens: [String], reply: CoachReply?) {
        var tokens: [String] = []
        var reply: CoachReply?
        for await event in stream {
            switch event {
            case .token(let token): tokens.append(token)
            case .finished(let finished): reply = finished
            }
        }
        return (tokens, reply)
    }

    func cravingFallbacks(_ language: AppLanguage = .en) -> [String] {
        (0..<Self.catalog.fallbackCount(.craving, language: language)).map {
            Self.catalog.fallback(.craving, language: language, index: $0)
        }
    }

    let craving = CoachTask.craving(userText: "I really want a cigarette right now.", history: [])

    // MARK: - Brief tests

    @Test func run_passesSafeReply_asAI() async {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "This wave will pass."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens == ["Breathe ", "slowly. ", "This wave will pass."])
        #expect(result.reply == CoachReply(text: "Breathe slowly. This wave will pass.", source: .ai))
    }

    @Test func run_blockedReply_returnsFallback() async {
        let model = ScriptedCoachModel(tokens: ["Just one ", "won't hurt."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens == ["Just one ", "won't hurt."])
        #expect(result.reply?.source == .fallback)
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
    }

    @Test func run_modelThrowsMidStream_returnsCravingFallback() async {
        let model = ScriptedCoachModel(tokens: ["You ", "can ", "do ", "this ", "now."], failAfter: 3)
        let result = await collect(service(model).run(craving))
        #expect(result.tokens.count == 3)
        #expect(result.reply?.source == .fallback)
        #expect(!(result.reply?.text.isEmpty ?? true))
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
    }

    @Test func run_nilModel_returnsFallback() async {
        let result = await collect(service(nil).run(craving))
        #expect(result.tokens.isEmpty)
        #expect(result.reply?.source == .fallback)
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
    }

    @Test func run_crisisText_neverCallsModel() async {
        let model = ScriptedCoachModel(tokens: ["Hi"])
        let task = CoachTask.craving(userText: "I want to die", history: [])
        let result = await collect(service(model, regionCode: "DE").run(task))
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
        #expect(result.tokens.isEmpty)
        #expect(result.reply?.source == .crisis)
        #expect(result.reply?.text.contains("0800 111 0 111") == true)
        #expect(result.reply?.text.contains("{") == false)
    }

    // MARK: - Further behaviour

    @Test func run_eveningCrisis_neverCallsModel_usesDefaultLineWithoutRegion() async {
        let model = ScriptedCoachModel(tokens: ["Hi"])
        let task = CoachTask.evening(userText: "Ich will sterben", snapshot: PromptBuilderTests.snapshot())
        let result = await collect(service(model, language: .de, regionCode: nil).run(task))
        #expect(model.streamCalls == 0)
        #expect(result.reply?.source == .crisis)
        #expect(result.reply?.text.contains(Self.catalog.crisisLine(regionCode: nil).phone) == true)
    }

    @Test func run_timeout_returnsFallback() async {
        let model = ScriptedCoachModel(tokens: ["Slow ", "reply."], tokenDelay: .seconds(10))
        let clock = ContinuousClock()
        let start = clock.now
        let result = await collect(service(model, timeout: .milliseconds(50)).run(craving))
        #expect(clock.now - start < .seconds(2))
        #expect(result.reply?.source == .fallback)
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
    }

    @Test func run_emptyReply_returnsFallback() async {
        let model = ScriptedCoachModel(tokens: ["  ", "\n"])
        let result = await collect(service(model).run(craving))
        #expect(result.reply?.source == .fallback)
    }

    @Test func run_inventedNumber_returnsFallback() async {
        let model = ScriptedCoachModel(tokens: ["In 3 days ", "it gets easier."])
        let result = await collect(service(model).run(craving))
        #expect(result.reply?.source == .fallback)
    }

    @Test func run_morningEchoesAllowedNumbers_passesAsAI() async {
        let fact = Self.catalog.fact(forHours: 76, language: .en)
        let task = CoachTask.morning(snapshot: PromptBuilderTests.snapshot(), profile: PromptBuilderTests.profile(), fact: fact)
        let model = ScriptedCoachModel(tokens: ["Day 3 ", "and €18.00 saved. ", "After 72 hours breathing gets easier."])
        let result = await collect(service(model).run(task))
        #expect(result.reply?.source == .ai)
    }

    @Test func run_sendsSystemAndUserPrompts() async {
        let model = ScriptedCoachModel(tokens: ["Okay."])
        _ = await collect(service(model, language: .it).run(craving))
        #expect(model.lastSystem?.contains("Reply only in Italian") == true)
        #expect(model.lastUser?.contains("I really want a cigarette right now.") == true)
    }

    @Test func run_eveningNilModel_returnsEveningFallback() async {
        let task = CoachTask.evening(userText: "Good day.", snapshot: PromptBuilderTests.snapshot())
        let result = await collect(service(nil).run(task))
        let good = (0..<Self.catalog.fallbackCount(.eveningGood, language: .en)).map {
            Self.catalog.fallback(.eveningGood, language: .en, index: $0)
        }
        #expect(result.reply?.source == .fallback)
        #expect(good.contains(result.reply?.text ?? ""))
    }

    // MARK: - Morning fallback rendering

    @Test(arguments: AppLanguage.allCases)
    func morningFallback_withFact_substitutesEverything(language: AppLanguage) async {
        let fact = Self.catalog.fact(forHours: 76, language: language)!
        for day in 0..<Self.catalog.fallbackCount(.morning, language: language) {
            let task = CoachTask.morning(
                snapshot: PromptBuilderTests.snapshot(days: day, money: 18),
                profile: PromptBuilderTests.profile(), fact: fact
            )
            let text = await collect(service(nil, language: language).run(task)).reply?.text ?? ""
            #expect(!text.contains("{"), "\(text)")
            #expect(text.contains("Day \(day)") || text.contains("\(day)"))
            #expect(text.contains("18") && text.contains("€"), "\(text)")
            #expect(text.contains("my daughter"))
            #expect(text.contains(fact.text(in: language)))
            #expect(!text.contains("  "))
        }
    }

    @Test(arguments: AppLanguage.allCases)
    func morningFallback_withoutFact_removesFactSentenceCleanly(language: AppLanguage) async {
        for day in 0..<Self.catalog.fallbackCount(.morning, language: language) {
            let task = CoachTask.morning(
                snapshot: PromptBuilderTests.snapshot(days: day, money: 0),
                profile: PromptBuilderTests.profile(), fact: nil
            )
            let reply = await collect(service(nil, language: language).run(task)).reply
            let text = reply?.text ?? ""
            #expect(reply?.source == .fallback)
            #expect(!text.contains("{"), "\(text)")
            #expect(!text.contains("  "), "\(text)")
            #expect(text == text.trimmingCharacters(in: .whitespacesAndNewlines))
            #expect(!text.hasSuffix(":"), "\(text)")
            #expect(text.hasSuffix(".") || text.hasSuffix("!"), "\(text)")
            #expect(text.contains("my daughter"))
        }
    }

    @Test func morningFallback_noReasons_dropsReasonSentence() async {
        let task = CoachTask.morning(
            snapshot: PromptBuilderTests.snapshot(days: 0), profile: PromptBuilderTests.profile(reasons: []), fact: nil
        )
        let text = await collect(service(nil).run(task)).reply?.text ?? ""
        #expect(text == "Good morning! Day 0 smoke-free, and you've already saved €18.00.")
    }

    @Test func morningFallback_reasonWithTrailingPeriod_noDoublePeriod() async {
        let task = CoachTask.morning(
            snapshot: PromptBuilderTests.snapshot(days: 0),
            profile: PromptBuilderTests.profile(reasons: ["my daughter."]), fact: nil
        )
        let text = await collect(service(nil).run(task)).reply?.text ?? ""
        #expect(!text.contains(".."), "\(text)")
    }

    // MARK: - Warm-up

    @Test func prepare_runsOneWarmupGeneration() async {
        let model = ScriptedCoachModel(tokens: ["a", "b"], tokenDelay: .milliseconds(10), loadDelay: .milliseconds(20))
        let coach = service(model)
        async let first: Void = coach.prepare()
        async let second: Void = coach.prepare()
        _ = await (first, second)
        await coach.prepare()
        #expect(model.streamCalls == 1)
    }

    @Test func run_afterPrepare_doesNotWarmUpAgain() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let coach = service(model)
        await coach.prepare()
        #expect(model.streamCalls == 1)
        let result = await collect(coach.run(craving))
        #expect(result.reply?.source == .ai)
        #expect(model.streamCalls == 2)
    }

    @Test func run_withoutPrepare_doesNotWarmUp() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        _ = await collect(service(model).run(craving))
        #expect(model.streamCalls == 1)
    }

    @Test func run_duringPrepare_waitsForWarmup() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly."], tokenDelay: .milliseconds(20), loadDelay: .milliseconds(30))
        let coach = service(model)
        let warmup = Task { await coach.prepare() }
        while model.loadCalls == 0 { await Task.yield() }
        let result = await collect(coach.run(craving))
        await warmup.value
        #expect(result.reply?.source == .ai)
        #expect(model.streamCalls == 2)
        #expect(model.maxConcurrentStreams == 1)
    }

    // MARK: - Serialization and cancellation

    @Test func concurrentRuns_neverOverlapOnModel() async {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly."], tokenDelay: .milliseconds(20))
        let coach = service(model)
        async let first = collect(coach.run(craving))
        async let second = collect(coach.run(craving))
        let (a, b) = await (first, second)
        #expect(a.reply?.source == .ai)
        #expect(b.reply?.source == .ai)
        #expect(model.streamCalls == 2)
        #expect(model.maxConcurrentStreams == 1)
    }

    @Test func cancelledRun_doesNotCallStream() async throws {
        let model = LoadIgnoringCancellationModel()
        let coach = service(model)
        let consumer = Task { await collect(coach.run(craving)) }
        while model.loadCalls == 0 { await Task.yield() }
        consumer.cancel()
        _ = await consumer.value
        try await Task.sleep(for: .milliseconds(300))
        #expect(model.streamCalls == 0)
    }

    @Test func cancelledWhileQueued_doesNotCallStream() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe."], tokenDelay: .milliseconds(150))
        let coach = service(model)
        let first = Task { await collect(coach.run(craving)) }
        while model.streamCalls == 0 { await Task.yield() }
        let queued = Task { await collect(coach.run(craving)) }
        try await Task.sleep(for: .milliseconds(30))
        queued.cancel()
        _ = await queued.value
        _ = await first.value
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.streamCalls == 1)
    }

    @Test func prepare_nilModel_isNoOp() async {
        await service(nil).prepare()
    }
}

/// `load()` ignores cancellation (like a model that is mid-download), then counts streams.
final class LoadIgnoringCancellationModel: CoachModel {
    private let counts = Mutex((load: 0, stream: 0))
    var loadCalls: Int { counts.withLock { $0.load } }
    var streamCalls: Int { counts.withLock { $0.stream } }

    func load() async throws {
        counts.withLock { $0.load += 1 }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { continuation.resume() }
        }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        counts.withLock { $0.stream += 1 }
        return AsyncThrowingStream { $0.yield("Breathe."); $0.finish() }
    }

    func unload() async {}
}
