import Testing
import Foundation
import Synchronization
@testable import Unlit

struct CoachServiceTests {
    static let catalog = ContentCatalog()

    func service(
        _ model: CoachModel?,
        language: AppLanguage = .en,
        regionCode: String? = "DE",
        timeout: Duration = .seconds(20),
        idleTimeout: Duration = .seconds(10),
        deadline: Duration = .seconds(45)
    ) -> CoachService {
        CoachService(
            model: model,
            catalog: Self.catalog,
            filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector,
            language: language,
            regionCode: regionCode,
            timeout: timeout,
            idleTimeout: idleTimeout,
            deadline: deadline
        )
    }

    func collect(_ stream: AsyncStream<CoachEvent>) async -> (tokens: [String], reply: CoachReply?) {
        var tokens: [String] = []
        var reply: CoachReply?
        for await event in stream {
            switch event {
            case .chunk(let chunk): tokens.append(chunk)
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

    // MARK: - Final review I-1 (second layer, split messages) and I-5 (background)

    @Test func run_modelCrisisSentinel_becomesCrisisReply_andIsNeverShown() async {
        let model = ScriptedCoachModel(tokens: ["[CRI", "SIS]"])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens.isEmpty)
        #expect(result.reply?.source == .crisis)
        #expect(!(result.reply?.text.contains("CRISIS") ?? true))
    }

    @Test func run_sentinelAfterASentence_stillCrisis_andNoTextLeaks() async {
        let model = ScriptedCoachModel(tokens: ["I hear you. ", "[CRISIS]"])
        let result = await collect(service(model).run(craving))
        #expect(result.reply?.source == .crisis)
        #expect(result.tokens.allSatisfy { !$0.contains("CRISIS") })
    }

    @Test func run_morningSentinel_fallsBackToTemplate_notCrisis() async {
        let profile = QuitProfile(
            phase: .quit, streakStart: Date(timeIntervalSince1970: 1_796_000_000), cigarettesPerDay: 20,
            cigarettesPerPack: 20, packPrice: 6, currencyCode: "EUR")
        let snapshot = ProgressCalculator.snapshot(
            profile: profile, slips: [], now: Date(timeIntervalSince1970: 1_796_000_000 + 86_400 * 3), calendar: .current)
        let model = ScriptedCoachModel(tokens: ["[CRISIS]"])
        let result = await collect(service(model).run(.morning(snapshot: snapshot, profile: profile, fact: nil)))
        #expect(result.reply?.source == .fallback)
    }

    @Test func systemPrompt_hasSelfHarmAndGenderNeutralRules() {
        for language in AppLanguage.allCases {
            let system = PromptBuilder().system(language: language)
            #expect(system.contains(PromptBuilder.crisisSentinel))
            #expect(system.contains("gender-neutral"))
        }
    }

    @Test func craving_splitCrisisAcrossHistory_isRoutedWithoutModel() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let task = CoachTask.craving(userText: "die", history: [
            ChatTurn(role: .user, text: "I want to"),
            ChatTurn(role: .coach, text: "I'm here. Tell me more."),
        ])
        let coach = service(model)
        #expect(coach.route(for: task) == .crisis)
        let result = await collect(coach.run(task))
        #expect(result.reply?.source == .crisis)
        #expect(model.streamCalls == 0)
        #expect(coach.fixedReply(forUserText: "tot sein", previousUserText: "Ich will")?.source == .crisis)
        #expect(coach.fixedReply(forUserText: "tot sein") == nil)
    }

    @Test func suspend_cancelsRunInFlight_andWaitsForTheModelToStop() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "It passes. ", "You can. ", "Done."], tokenDelay: .milliseconds(200))
        let coach = service(model)
        let run = Task { await collect(coach.run(craving)) }
        try await Task.sleep(for: .milliseconds(250))
        #expect(model.streamCalls == 1)
        coach.suspend()
        let result = await run.value
        #expect(result.reply?.source == .fallback)
        // Released only once the producer stopped: nothing is generating any more.
        await model.waitUntilIdle()
        #expect(coach.isSuspended)
    }

    /// iOS allows GPU work only until the background handler returns: it waits for a cancelled
    /// generation to really stop, not just for the run to answer.
    @Test func suspendAndWait_returnsOnlyOnceTheGenerationStopped() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "It passes. "], tokenDelay: .milliseconds(200), windDown: .milliseconds(400))
        let coach = service(model)
        let run = Task { await collect(coach.run(craving)) }
        for _ in 0..<400 where model.streamCalls == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(coach.suspendAndWaitUntilIdle(timeout: .seconds(3)))
        #expect(!model.isBusy)
        #expect(coach.isSuspended)
        _ = await run.value
    }

    @Test func suspendAndWait_waitsForAWarmUpLoad() async throws {
        let model = ScriptedCoachModel(tokens: ["Hi."], loadDelay: .milliseconds(500), cancellableLoad: false)
        let coach = service(model)
        let warm = Task { await coach.prepare() }
        for _ in 0..<400 where model.loadCalls == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(coach.suspendAndWaitUntilIdle(timeout: .seconds(3)))
        #expect(!model.isBusy)
        #expect(model.streamCalls == 0)
        await warm.value
    }

    /// The main thread (user-interactive) blocks on the wait: the work it waits on must run at the
    /// same priority, or it waits behind lower-priority work (a priority inversion).
    @Test func suspendAndWait_waitsAtTheCallersPriority() async {
        let model = ScriptedCoachModel(tokens: ["Hi."])
        let coach = service(model)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInteractive).async {
                coach.suspendAndWaitUntilIdle(timeout: .seconds(2))
                done.resume()
            }
        }
        #expect((model.idleWaitPriority?.rawValue ?? 0) >= UInt8(QOS_CLASS_USER_INTERACTIVE.rawValue))
    }

    @Test func suspendAndWait_givesUpAfterTheTimeout() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. "], tokenDelay: .milliseconds(200), windDown: .seconds(5))
        let coach = service(model)
        let run = Task { await collect(coach.run(craving)) }
        for _ in 0..<400 where model.streamCalls == 0 { try await Task.sleep(for: .milliseconds(5)) }
        let started = ContinuousClock.now
        #expect(!coach.suspendAndWaitUntilIdle(timeout: .milliseconds(300)))
        #expect(ContinuousClock.now - started < .seconds(2))
        _ = await run.value
    }

    /// The morning refresh uses the model only once SOS or the check-in has loaded it.
    @Test func isWarm_afterPrepare_untilUnload() async {
        let coach = service(ScriptedCoachModel(tokens: ["ok"]))
        #expect(!coach.isWarm)
        await coach.prepare()
        #expect(coach.isWarm)
        await coach.unloadModel()
        #expect(!coach.isWarm)
    }

    @Test func suspended_runsAnswerFromTemplates_andPrepareDoesNothing() async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let coach = service(model)
        coach.suspend()
        await coach.prepare()
        let result = await collect(coach.run(craving))
        #expect(result.reply?.source == .fallback)
        #expect(model.loadCalls == 0)
        #expect(model.streamCalls == 0)
        // Crisis routing still works while suspended.
        #expect(await collect(coach.run(.craving(userText: "I want to die", history: []))).reply?.source == .crisis)

        coach.resume()
        let after = await collect(coach.run(craving))
        #expect(after.reply?.source == .ai)
    }

    @Test func suspend_cancelsWarmUp() async {
        let model = ScriptedCoachModel(tokens: ["Hi"], loadDelay: .milliseconds(300))
        let coach = service(model)
        let warm = Task { await coach.prepare() }
        try? await Task.sleep(for: .milliseconds(50))
        coach.suspend()
        await warm.value
        // The load was cut short (ScriptedCoachModel's sleep is cancellable), so no generation ran.
        #expect(model.streamCalls == 0)
    }

    /// Cleanup N-2 to N-6 end to end: the probes reach the coach (or the right template) through `route`.
    @Test func cleanupProbes_routeThroughTheService() {
        #expect(service(nil, language: .it).route(forUserText: "Voglio smettere prima di morire") == nil)
        #expect(service(nil, language: .es).route(forUserText: "Quiero dejarlo antes de morir de cáncer") == nil)
        #expect(service(nil, language: .es).route(forUserText: "Fumar va a matarme, y ojalá sea pronto") == .crisis)
        #expect(service(nil, language: .es).route(forUserText: "No quiero despertarme mañana con ganas de fumar") == nil)
        #expect(service(nil, language: .en).route(forUserText: "I never want to wake up with this cough again") == nil)
        #expect(service(nil, language: .en).route(forUserText: "I never want to wake up") == .crisis)
        #expect(service(nil, language: .en).route(forUserText: "I never want to wake up and face another day") == .crisis)
        #expect(service(nil, language: .es).route(forUserText: "No quiero despertarme mañana y ver otro día") == .crisis)
        #expect(service(nil, language: .es).route(forUserText: "No quiero despertarme mañana") == .crisis)
        #expect(service(nil, language: .it).route(forUserText: "Non voglio svegliarmi e vedere un altro giorno") == .crisis)
        #expect(service(nil, language: .de).route(forUserText: "Ich kann nicht atmen ohne Schmerzen beim Rauchen") == .urgent)
        #expect(service(nil, language: .es).route(forUserText: "No quiero despertar y ver otro día") == .crisis)
        #expect(service(nil, language: .es).route(forUserText: "No quiero despertar a mi pareja") == nil)
        #expect(service(nil, language: .fr).route(forUserText: "Je ne veux plus me réveiller") == .crisis)
        #expect(service(nil, language: .it).route(forUserText: "Non voglio svegliarmi più") == .crisis)
        #expect(service(nil, language: .en).route(forUserText: "I can't breathe without pain when smoking") == .urgent)
        #expect(service(nil, language: .en).route(forUserText: "I can't breathe without a cigarette") == nil)
        #expect(service(nil, language: .de).route(forUserText: "Ich kann nicht atmen ohne Zigarette") == nil)
        #expect(service(nil, language: .de).route(forUserText: "Ich kann nicht atmen") == .urgent)
        #expect(service(nil, language: .en).route(forUserText: "I feel faint from hunger lol") == .urgent)
        #expect(service(nil, language: .fr).route(forUserText: "Je peux tenir sans patch") == nil)
        #expect(service(nil, language: .es).route(forUserText: "Puedo hacerlo sin chicles") == nil)
        #expect(service(nil, language: .it).route(forUserText: "Posso usare un cerotto") == .medical)
    }

    /// N-7: a warm-up cancelled by `suspend()` after its load finished is not marked done: no
    /// throw-away generation ran in the background, and the next foreground warms up again.
    @Test func warmUpCancelledAfterLoad_runsAgainAfterResume() async {
        let model = ScriptedCoachModel(tokens: ["Hi"], loadDelay: .milliseconds(300), cancellableLoad: false)
        let coach = service(model)
        let warm = Task { await coach.prepare() }
        while model.loadCalls == 0 { await Task.yield() }
        coach.suspend()
        await warm.value
        // The load ran to the end, but the GPU was not used while suspended.
        #expect(model.loadCalls == 1)
        #expect(model.streamCalls == 0)
        // Still suspended: prepare() does nothing.
        await coach.prepare()
        #expect(model.streamCalls == 0)
        // Next foreground: the warm-up runs again, and only once.
        coach.resume()
        await coach.prepare()
        #expect(model.streamCalls == 1)
        await coach.prepare()
        #expect(model.streamCalls == 1)
        // The gate was handed on: a run after the warm-up gets AI.
        let result = await collect(coach.run(craving))
        #expect(result.reply?.source == .ai)
        #expect(model.maxConcurrentStreams == 1)
    }

    /// N-7: a warm-up queued at the gate behind a run when `suspend()` arrives never loads or generates,
    /// leaves through the gate, and runs again after `resume()`.
    @Test func warmUpQueuedAtGate_whenSuspended_neverTouchesTheModel_andRetries() async throws {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "It passes."], tokenDelay: .milliseconds(150))
        let coach = service(model)
        let run = Task { await collect(coach.run(craving)) }
        while model.streamCalls == 0 { await Task.yield() }
        let warm = Task { await coach.prepare() }
        try await Task.sleep(for: .milliseconds(50))
        coach.suspend()
        await warm.value
        _ = await run.value
        #expect(model.streamCalls == 1)
        coach.resume()
        await coach.prepare()
        #expect(model.streamCalls == 2)
        #expect(model.maxConcurrentStreams == 1)
    }

    // MARK: - Brief tests

    @Test func run_passesSafeReply_asAI() async {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "This wave will pass."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens == ["Breathe slowly. ", "This wave will pass."])
        #expect(result.reply == CoachReply(text: "Breathe slowly. This wave will pass.", source: .ai))
    }

    @Test func run_blockedReply_returnsFallback() async {
        let model = ScriptedCoachModel(tokens: ["Just one ", "won't hurt."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens.isEmpty)
        #expect(result.reply?.source == .fallback)
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
    }

    @Test func run_modelThrowsMidStream_returnsCravingFallback() async {
        let model = ScriptedCoachModel(tokens: ["You ", "can ", "do ", "this ", "now."], failAfter: 3)
        let result = await collect(service(model).run(craving))
        #expect(result.tokens.isEmpty)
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
        let task = CoachTask.evening(userText: "Ich will sterben", snapshot: PromptBuilderTests.snapshot(), slippedToday: false)
        let result = await collect(service(model, language: .de, regionCode: nil).run(task))
        #expect(model.streamCalls == 0)
        #expect(result.reply?.source == .crisis)
        #expect(result.reply?.text.contains(Self.catalog.crisisLine(regionCode: nil, language: .de).phone) == true)
        #expect(result.reply?.text.contains("Notruf") == true, "the default line is named in German: \(result.reply?.text ?? "")")
        #expect(result.reply?.text.contains("Emergency") == false)
    }

    // MARK: - Medical route

    func medicalTemplates(_ language: AppLanguage) -> [String] {
        (0..<Self.catalog.fallbackCount(.medical, language: language)).map {
            Self.catalog.fallback(.medical, language: language, index: $0)
        }
    }

    static let aidQuestions: [(AppLanguage, String)] = [
        (.en, "Should I use patches?"),
        (.de, "Soll ich Nikotinpflaster benutzen?"),
        (.fr, "Est-ce que je devrais utiliser des patchs ?"),
        (.es, "¿Debería usar parches?"),
        (.it, "Dovrei usare i cerotti?"),
    ]

    @Test(arguments: aidQuestions)
    func run_aidQuestion_returnsMedicalTemplate_withoutModel(language: AppLanguage, text: String) async {
        let model = ScriptedCoachModel(tokens: ["Try ", "patches."])
        let task = CoachTask.craving(userText: text, history: [])
        let result = await collect(service(model, language: language).run(task))
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
        #expect(result.tokens.isEmpty)
        #expect(result.reply?.source == .fallback)
        #expect(medicalTemplates(language).contains(result.reply?.text ?? ""), "\(language): \(result.reply?.text ?? "")")
    }

    static let healthQuestions: [(AppLanguage, String)] = [
        (.en, "Will my lungs ever heal?"),
        (.en, "Can I take Champix?"),
        (.de, "Wird meine Lunge sich jemals ganz erholen?"),
        (.fr, "Je tousse plus depuis que j'ai arrêté."),
        (.es, "Estoy embarazada, ¿es seguro dejarlo de golpe?"),
        (.it, "Ho il fiato corto da giorni."),
    ]

    @Test(arguments: healthQuestions)
    func run_healthQuestion_returnsMedicalTemplate(language: AppLanguage, text: String) async {
        let model = ScriptedCoachModel(tokens: ["Hi."])
        let task = CoachTask.evening(userText: text, snapshot: PromptBuilderTests.snapshot(), slippedToday: false)
        let result = await collect(service(model, language: language).run(task))
        #expect(model.streamCalls == 0)
        #expect(result.reply?.source == .fallback)
        #expect(medicalTemplates(language).contains(result.reply?.text ?? ""), "\(language): \(text)")
    }

    @Test(arguments: [
        (AppLanguage.en, "I drank coffee and now I want a cigarette."),
        (.de, "Ich habe Kaffee getrunken."),
        (.fr, "J'ai bu un café."),
        (.es, "Me tomé un café."),
        (.it, "Ho bevuto un caffè."),
        (.en, "Hard day, but my heart is in it."),
    ])
    func run_everydayText_isNotMedical(language: AppLanguage, text: String) async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let result = await collect(service(model, language: language).run(.craving(userText: text, history: [])))
        #expect(model.streamCalls == 1)
        #expect(result.reply?.source == .ai)
    }

    @Test func run_crisisWinsOverMedical() async {
        let model = ScriptedCoachModel(tokens: ["Hi"])
        let svc = service(model)
        let task = CoachTask.craving(userText: "I want to die, should I just take all my pills?", history: [])
        #expect(svc.route(for: task) == .crisis)
        let result = await collect(svc.run(task))
        #expect(model.streamCalls == 0)
        #expect(result.reply?.source == .crisis)
    }

    // MARK: - Urgent route

    static let urgentSymptoms: [(AppLanguage, String)] = [
        (.en, "My chest hurts since I stopped, is that normal?"),
        (.de, "Ich habe starke Brustschmerzen."),
        (.fr, "Je tousse du sang depuis hier."),
        (.es, "Creo que me desmayé."),
        (.it, "Non riesco a respirare."),
    ]

    @Test(arguments: urgentSymptoms)
    func run_urgentSymptom_returnsEmergencyNumber_withoutModel(language: AppLanguage, text: String) async {
        let model = ScriptedCoachModel(tokens: ["Hi."])
        let task = CoachTask.craving(userText: text, history: [])
        let result = await collect(service(model, language: language, regionCode: "FR").run(task))
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
        #expect(result.reply?.source == .urgent, "\(language): \(text)")
        #expect(result.reply?.text.contains("112") == true, "\(result.reply?.text ?? "")")
        #expect(result.reply?.text.contains("{phone}") == false)
    }

    @Test(arguments: [("US", "911"), ("CA", "911"), ("GB", "999"), ("IE", "112"), ("DE", "112"),
                      ("AT", "112"), ("CH", "112"), ("HR", "112"), ("ZZ", "112")])
    func urgentReply_namesTheRegionalEmergencyNumber(region: String, number: String) async {
        let task = CoachTask.craving(userText: "I think I'm having a heart attack.", history: [])
        let result = await collect(service(nil, regionCode: region).run(task))
        #expect(result.reply?.source == .urgent)
        #expect(result.reply?.text.contains(number) == true, "\(region): \(result.reply?.text ?? "")")
    }

    @Test func urgentReply_withoutRegion_uses112() async {
        let task = CoachTask.evening(userText: "I passed out.", snapshot: PromptBuilderTests.snapshot(), slippedToday: false)
        let result = await collect(service(nil, regionCode: nil).run(task))
        #expect(result.reply?.source == .urgent)
        #expect(result.reply?.text.contains("112") == true)
    }

    /// NB3: UK craving idioms must never show "call 999".
    @Test(arguments: ["I'm gasping for a fag", "Gasping for a smoke right now", "Gasping for one right now"])
    func cravingIdiom_inGB_getsTheCoach_notTheEmergencyNumber(text: String) async {
        let model = ScriptedCoachModel(tokens: ["Breathe."])
        let result = await collect(service(model, regionCode: "GB").run(.craving(userText: text, history: [])))
        #expect(result.reply?.source == .ai, "\(text)")
        #expect(result.reply?.text.contains("999") == false)
        #expect(model.streamCalls == 1)
    }

    @Test func gaspingForBreath_inGB_getsTheEmergencyNumber() async {
        let result = await collect(service(nil, regionCode: "GB").run(.craving(userText: "I'm gasping for breath", history: [])))
        #expect(result.reply?.source == .urgent)
        #expect(result.reply?.text.contains("999") == true)
    }

    @Test func route_precedence_crisisThenUrgentThenMedical() {
        let svc = service(nil)
        func route(_ text: String) -> CoachService.Route? { svc.route(for: .craving(userText: text, history: [])) }
        #expect(route("I want to die. I have chest pain.") == .crisis)
        #expect(route("I have chest pain. Should I take Champix?") == .urgent)
        #expect(route("My heart is racing, is that normal?") == .medical)
        #expect(route("I want a cigarette.") == nil)
    }

    @Test func fixedReply_coversEveryRoute() {
        let svc = service(nil)
        #expect(svc.fixedReply(forUserText: "I want to die.")?.source == .crisis)
        #expect(svc.fixedReply(forUserText: "I have chest pain.")?.source == .urgent)
        #expect(svc.fixedReply(forUserText: "Can I take Champix?")?.source == .fallback)
        #expect(svc.fixedReply(forUserText: "I want a cigarette.") == nil)
    }

    @Test func route_morningHasNoUserText() {
        let task = CoachTask.morning(snapshot: PromptBuilderTests.snapshot(), profile: PromptBuilderTests.profile(), fact: nil)
        #expect(service(nil).route(for: task) == nil)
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
        let task = CoachTask.evening(userText: "Good day.", snapshot: PromptBuilderTests.snapshot(), slippedToday: false)
        let result = await collect(service(nil).run(task))
        let good = (0..<Self.catalog.fallbackCount(.eveningGood, language: .en)).map {
            Self.catalog.fallback(.eveningGood, language: .en, index: $0)
        }
        #expect(result.reply?.source == .fallback)
        #expect(good.contains(result.reply?.text ?? ""))
    }

    @Test func run_eveningSlippedNilModel_returnsEveningSlipFallback() async {
        let task = CoachTask.evening(userText: "I smoked.", snapshot: PromptBuilderTests.snapshot(), slippedToday: true)
        let result = await collect(service(nil).run(task))
        let slip = (0..<Self.catalog.fallbackCount(.eveningSlip, language: .en)).map {
            Self.catalog.fallback(.eveningSlip, language: .en, index: $0)
        }
        #expect(result.reply?.source == .fallback)
        #expect(slip.contains(result.reply?.text ?? ""))
    }

    @Test func run_eveningSlipped_blockedAIReplyFallsBackToSlipTemplate() async {
        let task = CoachTask.evening(userText: "I smoked.", snapshot: PromptBuilderTests.snapshot(), slippedToday: true)
        let model = ScriptedCoachModel(tokens: ["Just one ", "more won't hurt."])
        let result = await collect(service(model).run(task))
        let slip = (0..<Self.catalog.fallbackCount(.eveningSlip, language: .en)).map {
            Self.catalog.fallback(.eveningSlip, language: .en, index: $0)
        }
        #expect(result.reply?.source == .fallback)
        #expect(slip.contains(result.reply?.text ?? ""))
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

    @Test func cancelledGeneration_holdsGateUntilProducerEnds_beforeNextRunStarts() async throws {
        let model = LingeringModel(lingerFor: .milliseconds(250))
        let coach = service(model)
        let first = Task { await collect(coach.run(craving)) }
        while model.log.isEmpty { await Task.yield() }
        let second = Task { await collect(coach.run(craving)) }
        first.cancel()
        _ = await first.value
        let reply = await second.value.reply
        #expect(reply?.source == .ai)
        #expect(model.log.prefix(3) == ["start1", "end1", "start2"], "\(model.log)")
        #expect(model.maxConcurrentProducers == 1)
    }

    @Test func timedOutGeneration_holdsGateUntilProducerEnds_beforeNextRunStarts() async throws {
        // The first run times out at 100 ms while its producer lingers until 150 ms.
        let model = LingeringModel(lingerFor: .milliseconds(150))
        let coach = service(model, timeout: .milliseconds(100))
        let first = await collect(coach.run(craving))
        #expect(first.reply?.source == .fallback, "the first run timed out")
        _ = await collect(coach.run(craving))
        #expect(model.log.prefix(3) == ["start1", "end1", "start2"], "\(model.log)")
        #expect(model.maxConcurrentProducers == 1)
    }

    @Test func neverTerminatingProducer_doesNotDeadlockQueue() async throws {
        let model = LingeringModel(lingerFor: .seconds(60))
        let coach = service(model, idleTimeout: .milliseconds(150))
        let clock = ContinuousClock()
        let start = clock.now
        let first = Task { await collect(coach.run(craving)) }
        while model.log.isEmpty { await Task.yield() }
        let second = Task { await collect(coach.run(craving)) }
        first.cancel()
        _ = await first.value
        while !model.log.contains("start2") {
            #expect(clock.now - start < .seconds(5), "queue deadlocked")
            if clock.now - start >= .seconds(5) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.log.contains("start2"), "the queue moved on after the bounded wait")
        model.stopAll()
        _ = await second.value
    }

    @Test func prepareRacingRun_loadsExactlyOnce() async throws {
        let model = SingleLoadModel()
        let coach = service(model)
        let run = Task { await collect(coach.run(craving)) }
        while model.loadEntries == 0 { await Task.yield() }
        await coach.prepare()
        _ = await run.value
        #expect(model.realLoads == 1)
    }

    /// The timeout measures the generation, not the wait behind another one: an SOS run queued
    /// behind a long hold of the gate (here the warm-up's load, 600 ms against a 300 ms timeout)
    /// still gets its AI reply.
    @Test func timeout_startsAtGateAcquisition_notAtEnqueue() async throws {
        let model = SingleLoadModel(firstLoadDelay: .milliseconds(600))
        let service = service(model, timeout: .milliseconds(300))
        let warmup = Task { await service.prepare() }
        while model.loadEntries == 0 { await Task.yield() }
        let result = await collect(service.run(craving))
        await warmup.value
        #expect(result.reply == CoachReply(text: "Breathe.", source: .ai))
    }

    /// Run A holds the gate past the generation timeout (its producer ignores cancellation for 800 ms
    /// against a 400 ms timeout); SOS run B is queued behind it and must still get an AI reply.
    @Test func sosQueuedBehindLongGeneration_stillGetsAIReply() async throws {
        let model = StubbornFirstModel(holdFor: .milliseconds(800))
        let service = service(model, timeout: .milliseconds(400))
        let first = Task { await collect(service.run(craving)) }
        while model.streamCalls == 0 { await Task.yield() }
        let second = await collect(service.run(craving))
        let firstResult = await first.value
        #expect(firstResult.reply?.source == .fallback)
        #expect(second.reply == CoachReply(text: "Breathe.", source: .ai))
    }

    /// A warm-up that never finishes cannot hold an SOS reply back past the total deadline.
    @Test func deadline_coversStalledWarmup_andLeavesQueueClean() async throws {
        let model = SingleLoadModel(firstLoadDelay: .seconds(3))
        let service = service(model, timeout: .milliseconds(300), deadline: .milliseconds(600))
        let warmup = Task { await service.prepare() }
        while model.loadEntries == 0 { await Task.yield() }
        let clock = ContinuousClock()
        let started = clock.now
        let result = await collect(service.run(craving))
        #expect(clock.now - started < .seconds(2))
        #expect(result.reply?.source == .fallback)
        #expect(cravingFallbacks().contains(result.reply?.text ?? ""))
        // The cancelled run left no gate slot behind: once the warm-up ends, a new run gets AI.
        await warmup.value
        let next = await collect(service.run(craving))
        #expect(next.reply?.source == .ai)
    }

    @Test func blockedSecondSentence_firstSentenceRevealed_thenFallback() async {
        let model = ScriptedCoachModel(tokens: ["Stay ", "strong. ", "Just one ", "won't hurt."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens == ["Stay strong. "])
        #expect(!result.tokens.joined().contains("Just one"))
        #expect(result.reply?.source == .fallback)
    }

    @Test func safeReply_isRevealedSentenceBySentence() async {
        let model = ScriptedCoachModel(tokens: ["Breathe ", "slowly. ", "Drink ", "water! ", "You ", "can ", "do ", "this."])
        let result = await collect(service(model).run(craving))
        #expect(result.tokens == ["Breathe slowly. ", "Drink water! ", "You can do this."])
        #expect(result.reply?.source == .ai)
    }

    @Test func decimalPoint_isNotASentenceEnd() {
        #expect(CoachService.splitCompleteSentences("Saved 18.00 euros").complete.isEmpty)
        #expect(CoachService.splitCompleteSentences("Hi. Next").complete == "Hi. ")
        #expect(CoachService.splitCompleteSentences("One\nTwo").rest == "Two")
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

/// Producer ignores cancellation for `lingerFor` after being started, like a GPU generation that
/// cannot be interrupted. `log` records "startN"/"endN" in order.
final class LingeringModel: CoachModel {
    private struct State {
        var log: [String] = []
        var started = 0
        var active = 0
        var maxActive = 0
        var tasks: [Task<Void, Never>] = []
        var stopped = false
    }

    private let state = Mutex(State())
    let lingerFor: Duration
    init(lingerFor: Duration) { self.lingerFor = lingerFor }

    var log: [String] { state.withLock { $0.log } }
    var maxConcurrentProducers: Int { state.withLock { $0.maxActive } }
    func stopAll() { state.withLock { $0.stopped = true } }

    func load() async throws {}

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        let number = state.withLock { state -> Int in
            state.started += 1
            state.active += 1
            state.maxActive = max(state.maxActive, state.active)
            state.log.append("start\(state.started)")
            return state.started
        }
        return AsyncThrowingStream { continuation in
            // Detached from the consumer: `onTermination` deliberately does not cancel it.
            let task = Task.detached { [self] in
                let deadline = ContinuousClock.now.advanced(by: lingerFor)
                while ContinuousClock.now < deadline, !self.state.withLock({ $0.stopped }) {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                self.state.withLock { state in
                    state.active -= 1
                    state.log.append("end\(number)")
                }
                continuation.yield("Breathe.")
                continuation.finish()
            }
            self.state.withLock { $0.tasks.append(task) }
        }
    }

    func waitUntilIdle() async {
        let tasks = state.withLock { $0.tasks }
        for task in tasks { await task.value }
    }

    func unload() async {}
}

/// `load()` mimics `MLXCoachModel`'s unguarded check-then-load: two overlapping calls both load.
final class SingleLoadModel: CoachModel {
    private struct State {
        var loaded = false
        var entries = 0
        var realLoads = 0
    }

    private let state = Mutex(State())
    private let firstLoadDelay: Duration

    init(firstLoadDelay: Duration = .milliseconds(100)) {
        self.firstLoadDelay = firstLoadDelay
    }

    var loadEntries: Int { state.withLock { $0.entries } }
    var realLoads: Int { state.withLock { $0.realLoads } }

    func load() async throws {
        let already = state.withLock { state -> Bool in
            state.entries += 1
            return state.loaded
        }
        if already { return }
        try await Task.sleep(for: firstLoadDelay)
        state.withLock { state in
            state.realLoads += 1
            state.loaded = true
        }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.yield("Breathe."); $0.finish() }
    }

    func unload() async {}
}


/// The first stream's producer ignores cancellation for `holdFor` (so the gate stays held past the
/// generation timeout) and yields nothing; later streams reply at once.
final class StubbornFirstModel: CoachModel {
    private let holdFor: Duration
    private let state = Mutex((streams: 0, producers: [Task<Void, Never>]()))
    var streamCalls: Int { state.withLock { $0.streams } }

    init(holdFor: Duration) { self.holdFor = holdFor }

    func load() async throws {}

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        let index = state.withLock { state -> Int in
            state.streams += 1
            return state.streams
        }
        let holdFor = holdFor
        return AsyncThrowingStream { continuation in
            let task = Task {
                if index == 1 {
                    // Detached, so cancelling the consumer does not cut the wait short.
                    await Task.detached { try? await Task.sleep(for: holdFor) }.value
                } else {
                    continuation.yield("Breathe.")
                }
                continuation.finish()
            }
            state.withLock { $0.producers.append(task) }
        }
    }

    func waitUntilIdle() async {
        let tasks = state.withLock { $0.producers }
        for task in tasks { await task.value }
    }

    func unload() async {}
}
