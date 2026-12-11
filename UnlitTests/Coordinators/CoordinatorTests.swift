import Synchronization
import Testing
import Foundation
import Combine
@testable import Unlit

@MainActor
final class FakeModelDownloader: ModelDownloading {
    let subject: CurrentValueSubject<ModelState, Never>
    init(_ state: ModelState = .notDownloaded) { subject = CurrentValueSubject(state) }
    var state: AnyPublisher<ModelState, Never> { subject.eraseToAnyPublisher() }
    private(set) var startCalls = 0
    private(set) var cancelCalls = 0
    private(set) var deleteCalls = 0
    private(set) var resumeCalls = 0
    struct DeleteError: Error {}
    var deleteFails = false
    func start() { startCalls += 1 }
    func cancel() { cancelCalls += 1 }
    func resumeIfNeeded() { resumeCalls += 1 }
    func deleteModel() throws {
        deleteCalls += 1
        if deleteFails { throw DeleteError() }
        subject.send(.notDownloaded)
    }
}

extension AppEnvironment {
    /// Environment with fakes: in-memory store, fake notification centre, scripted model.
    static func test(
        profile: QuitProfile? = nil,
        center: FakeNotificationCenter = FakeNotificationCenter(),
        model: ScriptedCoachModel = ScriptedCoachModel(tokens: ["ok"]),
        downloader: FakeModelDownloader = FakeModelDownloader(),
        profiles: (any ProfileStore)? = nil,
        subscriptions: any Subscribing = FakeSubscriptionService(),
        appleIntelligence: AppleIntelligenceStatus = .unsupported,
        deviceFitsModel: Bool = true,
        launchSettle: @escaping @Sendable () async -> Void = {}
    ) -> AppEnvironment {
        let store = InMemoryStore(profile: profile)
        let catalog = ContentCatalog()
        let coach = CoachService(
            model: model, catalog: catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE"
        )
        return AppEnvironment(
            profiles: profiles ?? store, journal: store, messages: store, notifications: center,
            catalog: catalog, language: .en, coachService: coach, modelDownload: downloader,
            subscriptions: subscriptions, deviceFitsModel: deviceFitsModel, appleIntelligence: appleIntelligence, defaults: UserDefaults(suiteName: "coordinator-tests-\(UUID().uuidString)")!,
            debounceInterval: .milliseconds(10),
            launchSettle: launchSettle
        )
    }
}

/// A launch pause the test ends by hand.
final class LaunchGate: Sendable {
    private let state = Mutex<(open: Bool, waiters: [CheckedContinuation<Void, Never>])>((false, []))
    func wait() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { s -> Bool in
                if s.open { return true }
                s.waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }
    func open() {
        let waiters = state.withLock { s in s.open = true; defer { s.waiters = [] }; return s.waiters }
        waiters.forEach { $0.resume() }
    }
}

/// Profile store whose `load` throws; counts writes.
actor FailingProfileStore: ProfileStore {
    struct LoadError: Error {}
    private(set) var saves = 0
    var failing = true
    func setFailing(_ value: Bool) { failing = value }
    func load() throws -> QuitProfile? {
        if failing { throw LoadError() }
        return nil
    }
    func save(_ profile: QuitProfile) { saves += 1 }
}

@MainActor
struct CoordinatorTests {
    static let profile = QuitProfile(
        phase: .quit, streakStart: Date(timeIntervalSince1970: 1_796_000_000), cigarettesPerDay: 20,
        cigarettesPerPack: 20, packPrice: 6, currencyCode: "EUR"
    )

    @Test func start_noProfile_showsOnboarding() async {
        let coordinator = AppCoordinator(environment: .test())
        #expect(coordinator.flow == .loading)
        await coordinator.start()
        #expect(coordinator.flow == .onboarding)
    }

    // MARK: - Unlit Pro (the AI coach)

    /// Without Pro the app is fully usable: reminders and milestones are scheduled, only the coach's
    /// model stays off (short tips and templates).
    @Test func start_profileWithoutPro_isMain_withReminders_coachOff() async throws {
        let center = FakeNotificationCenter()
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let downloader = FakeModelDownloader()
        let environment = AppEnvironment.test(profile: Self.profile, center: center, downloader: downloader, subscriptions: subscriptions)
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {})
        await coordinator.start()
        func done() -> Bool {
            center.items.contains { $0.id.hasPrefix("morning-") } && center.items.contains { $0.id.hasPrefix("evening-") }
                && center.items.contains { $0.id.hasPrefix("milestone-") }
        }
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(subscriptions.refreshCalls >= 1)
        #expect(coordinator.flow == .main)
        #expect(done())
        #expect(environment.coachService.isSuspended)
        #expect(downloader.resumeCalls == 0)
    }

    @Test func start_profileAndActive_isMain() async {
        let environment = AppEnvironment.test(profile: Self.profile, subscriptions: FakeSubscriptionService(status: .active))
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {})
        await coordinator.start()
        #expect(coordinator.flow == .main)
        #expect(!environment.coachService.isSuspended)
    }

    @Test func noProfile_inactive_stillOnboarding() async {
        let coordinator = AppCoordinator(environment: .test(subscriptions: FakeSubscriptionService(status: .inactive)))
        await coordinator.start()
        #expect(coordinator.flow == .onboarding)
    }

    @Test func expiryWhileOpen_staysMain_keepsReminders_turnsCoachOff() async throws {
        let center = FakeNotificationCenter()
        let subscriptions = FakeSubscriptionService(status: .active)
        let environment = AppEnvironment.test(profile: Self.profile, center: center, subscriptions: subscriptions)
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {})
        await coordinator.start()
        for _ in 0..<100 where !center.items.contains(where: { $0.id.hasPrefix("milestone-") }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        let before = center.items.count
        #expect(before > 0)

        subscriptions.setStatus(.inactive)
        try await Task.sleep(for: .milliseconds(200))
        #expect(coordinator.flow == .main)
        #expect(environment.coachService.isSuspended)
        #expect(center.items.count == before)
    }

    @Test func profileChange_restart_reschedulesMilestones() async throws {
        let center = FakeNotificationCenter()
        let environment = AppEnvironment.test(profile: Self.profile, center: center)
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {})
        await coordinator.start()
        var restarted = Self.profile
        let newStart = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded(.down))
        restarted.streakStart = newStart
        restarted.savingsAccrualStart = Self.profile.streakStart
        environment.publishProfileChange(restarted)
        let expected = MilestoneSchedule.deliveryDate(of: .day1, from: newStart, calendar: .current)
        func day1() -> Date? {
            center.items.first { $0.id == "milestone-0" }.flatMap { Calendar.current.date(from: $0.at) }
        }
        for _ in 0..<100 where day1() != expected { try await Task.sleep(for: .milliseconds(10)) }
        #expect(day1() == expected)
    }

    @Test func purchaseWhileOpen_turnsCoachOn_andResumesTheDownload() async throws {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let downloader = FakeModelDownloader()
        let environment = AppEnvironment.test(profile: Self.profile, downloader: downloader, subscriptions: subscriptions)
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {})
        await coordinator.start()
        #expect(environment.coachService.isSuspended)

        subscriptions.setStatus(.active)
        try await Task.sleep(for: .milliseconds(50))
        #expect(coordinator.flow == .main)
        #expect(!environment.coachService.isSuspended)
        #expect(downloader.resumeCalls >= 1)
    }

    @Test func foregroundWithoutPro_keepsTheCoachOff() async throws {
        let foreground = PassthroughSubject<Void, Never>()
        let downloader = FakeModelDownloader()
        let environment = AppEnvironment.test(
            profile: Self.profile, downloader: downloader, subscriptions: FakeSubscriptionService(status: .inactive))
        let coordinator = AppCoordinator(
            environment: environment, scheduleBackgroundRefresh: {}, foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        foreground.send()
        try await Task.sleep(for: .milliseconds(200))
        #expect(coordinator.flow == .main)
        #expect(environment.coachService.isSuspended)
        #expect(downloader.resumeCalls == 0)
    }

    @Test func foregroundAndProfileChange_withoutProfile_neverAsksPermissionOrUsesModel() async throws {
        let center = FakeNotificationCenter()
        let model = ScriptedCoachModel(tokens: ["ok"])
        let foreground = PassthroughSubject<Void, Never>()
        let environment = AppEnvironment.test(center: center, model: model)
        let coordinator = AppCoordinator(environment: environment, foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        foreground.send()
        try await Task.sleep(for: .milliseconds(300))
        // The refresh really ran (it cleared pending messages) but asked for nothing.
        #expect(center.removeAllCalls >= 1)
        #expect(center.authorizationCalls == 0)
        #expect(model.streamCalls == 0)
    }

    @Test func foreground_reschedulesEveningReminder_onceNotificationsAreAllowed() async throws {
        let center = FakeNotificationCenter(authorized: false)
        let foreground = PassthroughSubject<Void, Never>()
        let environment = AppEnvironment.test(profile: Self.profile, center: center)
        let coordinator = AppCoordinator(
            environment: environment, scheduleBackgroundRefresh: {}, foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        foreground.send()
        try await Task.sleep(for: .milliseconds(300))
        // Denied: a no-op.
        #expect(center.items.filter { $0.id.hasPrefix("evening-") }.isEmpty)

        center.setAuthorized(true)
        foreground.send()
        try await Task.sleep(for: .milliseconds(300))
        foreground.send()
        try await Task.sleep(for: .milliseconds(300))
        // Allowed in iOS Settings: back on the next foreground, and never duplicated.
        let evening = center.items.filter { $0.id.hasPrefix("evening-") }
        #expect(evening.count == 1)
        #expect(evening.first?.repeats == true)
    }

    @Test func foreground_beforeOnboarding_doesNotScheduleEveningReminder() async throws {
        let center = FakeNotificationCenter()
        let foreground = PassthroughSubject<Void, Never>()
        let coordinator = AppCoordinator(
            environment: .test(center: center), scheduleBackgroundRefresh: {}, foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        foreground.send()
        try await Task.sleep(for: .milliseconds(300))
        #expect(center.items.isEmpty)
        #expect(center.authorizationCalls == 0)
    }

    @Test func start_loadThrows_showsStorageError_neverWritesOrRefreshes() async throws {
        let failing = FailingProfileStore()
        let center = FakeNotificationCenter()
        let foreground = PassthroughSubject<Void, Never>()
        var backgroundSubmits = 0
        let coordinator = AppCoordinator(
            environment: .test(center: center, profiles: failing),
            scheduleBackgroundRefresh: { backgroundSubmits += 1 },
            foreground: foreground.eraseToAnyPublisher()
        )
        await coordinator.start()
        #expect(coordinator.flow == .storageError)
        foreground.send()
        try await Task.sleep(for: .milliseconds(200))
        #expect(await failing.saves == 0)
        #expect(center.removeAllCalls == 0)
        #expect(center.authorizationCalls == 0)
        #expect(backgroundSubmits == 0)

        // Retry after the store recovers: no profile, no error -> onboarding.
        await failing.setFailing(false)
        await coordinator.start()
        #expect(coordinator.flow == .onboarding)
    }

    @Test func start_withProfile_submitsBackgroundRefresh() async {
        var submits = 0
        let coordinator = AppCoordinator(environment: .test(profile: Self.profile), scheduleBackgroundRefresh: { submits += 1 })
        await coordinator.start()
        #expect(submits == 1)
    }

    @Test func finishOnboarding_submitsBackgroundRefresh() async {
        var submits = 0
        let coordinator = AppCoordinator(environment: .test(), scheduleBackgroundRefresh: { submits += 1 })
        await coordinator.start()
        #expect(submits == 0)
        await coordinator.finishOnboarding(Self.profile)
        #expect(submits == 1)
    }

    // MARK: - Final review I-5: background

    @Test func background_cancelsGeneration_andSuspendsCoach_untilForeground() async throws {
        let model = ScriptedCoachModel(
            tokens: ["Breathe ", "slowly. ", "It passes. ", "Done."], tokenDelay: .milliseconds(150), windDown: .milliseconds(300))
        let foreground = PassthroughSubject<Void, Never>()
        let background = PassthroughSubject<Void, Never>()
        let environment = AppEnvironment.test(profile: Self.profile, model: model, downloader: FakeModelDownloader(.notDownloaded))
        let coordinator = AppCoordinator(
            environment: environment, scheduleBackgroundRefresh: {},
            foreground: foreground.eraseToAnyPublisher(), background: background.eraseToAnyPublisher())
        await coordinator.start()
        let coach = environment.coachService
        let run = Task { () -> CoachReply? in
            var reply: CoachReply?
            for await event in coach.run(.craving(userText: "I want a cigarette", history: [])) {
                if case .finished(let finished) = event { reply = finished }
            }
            return reply
        }
        for _ in 0..<400 where model.streamCalls == 0 { try await Task.sleep(for: .milliseconds(5)) }
        background.send()
        #expect(coach.isSuspended)
        // The background handler returned only once the model stopped: no GPU work after it.
        #expect(!model.isBusy)
        #expect(await run.value?.source == .fallback)
        let calls = model.streamCalls

        // Nothing reaches the model while in the background.
        environment.publishProfileChange(Self.profile)
        try await Task.sleep(for: .milliseconds(300))
        #expect(model.streamCalls == calls)

        foreground.send()
        #expect(!coach.isSuspended)
    }

    /// Final review I-4: an unfinished download resumes on launch and on every foreground.
    @Test func startAndForeground_resumeTheModelDownload() async throws {
        let downloader = FakeModelDownloader(.waitingForWiFi)
        let foreground = PassthroughSubject<Void, Never>()
        let coordinator = AppCoordinator(
            environment: .test(downloader: downloader), scheduleBackgroundRefresh: {},
            foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        #expect(downloader.resumeCalls == 1)
        foreground.send()
        #expect(downloader.resumeCalls == 2)
    }

    @Test func launchInBackground_suspendsCoach() async {
        let environment = AppEnvironment.test(profile: Self.profile)
        let coordinator = AppCoordinator(environment: environment, scheduleBackgroundRefresh: {}, isInBackground: { true })
        await coordinator.start()
        #expect(environment.coachService.isSuspended)
    }

    @Test func start_withProfile_showsMain() async {
        let coordinator = AppCoordinator(environment: .test(profile: Self.profile))
        await coordinator.start()
        #expect(coordinator.flow == .main)
    }

    @Test func finishOnboarding_savesPublishesAndRefreshes() async throws {
        let center = FakeNotificationCenter()
        let environment = AppEnvironment.test(center: center)
        let coordinator = AppCoordinator(environment: environment)
        await coordinator.start()
        var received: [QuitProfile] = []
        let sub = environment.profileChanges.sink { received.append($0) }
        await coordinator.finishOnboarding(Self.profile)
        #expect(coordinator.flow == .main)
        #expect(try await environment.profiles.load() == Self.profile)
        #expect(received == [Self.profile])
        // Onboarding's notifications step asks; the refresh only checks the permission (M-9).
        #expect(center.authorizationCalls == 0)
        #expect(!center.items.isEmpty)
        sub.cancel()
    }

    @Test func finishOnboarding_saveFails_returnsFalse_staysInOnboarding() async {
        let coordinator = AppCoordinator(environment: .test(profiles: SaveFailingProfileStore(failing: true)))
        await coordinator.start()
        let saved = await coordinator.finishOnboarding(Self.profile)
        #expect(saved == false)
        #expect(coordinator.flow == .onboarding)
    }

    @Test func finishOnboarding_success_returnsTrue() async {
        let coordinator = AppCoordinator(environment: .test())
        #expect(await coordinator.finishOnboarding(Self.profile))
    }

    @Test func onboarding_welcome_leadsToPhase() {
        let coordinator = OnboardingCoordinator()
        coordinator.next(from: .welcome, choice: nil)
        #expect(coordinator.path == [.phase])
    }

    @Test func onboarding_alreadyQuit_skipsQuitDate() {
        let coordinator = OnboardingCoordinator()
        coordinator.next(from: .phase, choice: .alreadyQuit(since: .now))
        #expect(coordinator.path == [.smokingHabits])
        coordinator.next(from: .smokingHabits, choice: nil)
        coordinator.next(from: .reasons, choice: nil)
        coordinator.next(from: .triggers, choice: nil)
        coordinator.next(from: .paywall, choice: nil)
        coordinator.next(from: .notifications, choice: nil)
        #expect(coordinator.path == [.smokingHabits, .reasons, .triggers, .paywall, .notifications, .modelDownload])
    }

    @Test func onboarding_alreadySubscribed_skipsPaywall() {
        let coordinator = OnboardingCoordinator()
        coordinator.next(from: .triggers, choice: nil, skipsPaywall: true)
        #expect(coordinator.path == [.notifications])
    }

    @Test func onboarding_preparing_includesQuitDate() {
        let coordinator = OnboardingCoordinator()
        coordinator.next(from: .phase, choice: .quitOn(.now))
        #expect(coordinator.path == [.quitDate])
        coordinator.next(from: .quitDate, choice: nil)
        #expect(coordinator.path == [.quitDate, .smokingHabits])
    }

    @Test func onboarding_lastStep_callsFinish() {
        let coordinator = OnboardingCoordinator()
        var finished = 0
        coordinator.onFinish = { finished += 1 }
        coordinator.next(from: .modelDownload, choice: nil)
        #expect(finished == 1)
    }

    @Test func main_slipOpen_holdsCelebration() {
        let coordinator = MainCoordinator()
        #expect(coordinator.canCelebrate)
        coordinator.show(.slip)
        #expect(!coordinator.canCelebrate)
        coordinator.tab = .settings
        #expect(!coordinator.canCelebrate)
        coordinator.homePath = []
        #expect(coordinator.canCelebrate)
    }

    @Test func main_showSOS_setsSheet() {
        let coordinator = MainCoordinator()
        coordinator.show(.sos)
        #expect(coordinator.sheet == .sos)
        #expect(coordinator.activePath.isEmpty)
        coordinator.dismiss()
        #expect(coordinator.sheet == nil)
    }

    @Test func main_showRoute_appendsToActiveTabPathOnly() {
        let coordinator = MainCoordinator()
        coordinator.tab = .settings
        coordinator.show(.about)
        #expect(coordinator.settingsPath == [.about])
        #expect(coordinator.homePath.isEmpty)
        #expect(coordinator.checkInPath.isEmpty)
        #expect(coordinator.sheet == nil)
        coordinator.tab = .home
        coordinator.show(.slip)
        #expect(coordinator.homePath == [.slip])
        #expect(coordinator.settingsPath == [.about])
    }

    @Test func main_licensesFromAbout_pushOnTheSettingsStack() {
        let coordinator = MainCoordinator()
        coordinator.tab = .settings
        coordinator.show(.about)
        coordinator.show(.licenses)
        #expect(coordinator.settingsPath == [.about, .licenses])
        #expect(coordinator.sheet == nil)
    }

    @Test func start_modelAlreadyReady_warmsUpInBackground() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let coordinator = AppCoordinator(environment: .test(model: model, downloader: FakeModelDownloader(.ready(URL(filePath: "/tmp/m")))))
        await coordinator.start()
        try await waitUntil { model.loadCalls == 1 }
    }

    @Test func start_modelNotReady_noWarmUpUntilReady() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let downloader = FakeModelDownloader()
        let coordinator = AppCoordinator(environment: .test(model: model, downloader: downloader))
        await coordinator.start()
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.loadCalls == 0)
        downloader.subject.send(.ready(URL(filePath: "/tmp/m")))
        try await waitUntil { model.loadCalls == 1 }
    }

    // MARK: Apple Intelligence

    @Test func appleReady_launch_warmsUpWithoutDownloadState() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let downloader = FakeModelDownloader(.notDownloaded)
        let foreground = PassthroughSubject<Void, Never>()
        let coordinator = AppCoordinator(
            environment: .test(model: model, downloader: downloader, appleIntelligence: .ready),
            scheduleBackgroundRefresh: {}, foreground: foreground.eraseToAnyPublisher())
        await coordinator.start()
        try await waitUntil { model.loadCalls == 1 }
        foreground.send()
        #expect(downloader.resumeCalls == 0)
    }

    /// Loading the model (and the GPU work that follows) at the moment the first screen appears made the
    /// app stutter for a few seconds. At launch the model waits until the app has settled; the morning
    /// notifications are scheduled at once from templates.
    @Test func launch_modelWaitsForTheAppToSettle() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let center = FakeNotificationCenter()
        let gate = LaunchGate()
        let coordinator = AppCoordinator(
            environment: .test(
                profile: Self.profile, center: center, model: model,
                downloader: FakeModelDownloader(.ready(URL(filePath: "/tmp/m"))),
                launchSettle: { await gate.wait() }),
            scheduleBackgroundRefresh: {})
        await coordinator.start()
        try await waitUntil { center.items.contains { $0.id.hasPrefix("morning-") } }
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.loadCalls == 0)
        #expect(model.streamCalls == 0)
        gate.open()
        // The warm-up and the AI morning messages (the fake counts a load per run).
        try await waitUntil { model.loadCalls >= 1 && model.streamCalls > 1 }
    }

    @Test func appleReady_withoutPro_noWarmUp() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let downloader = FakeModelDownloader()
        let coordinator = AppCoordinator(
            environment: .test(
                profile: Self.profile, model: model, downloader: downloader,
                subscriptions: FakeSubscriptionService(status: .inactive), appleIntelligence: .ready),
            scheduleBackgroundRefresh: {})
        await coordinator.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(coordinator.flow == .main)
        #expect(model.loadCalls == 0)
        #expect(downloader.resumeCalls == 0)
    }

    @Test func applePreparing_launch_noWarmUp_noResume() async throws {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let downloader = FakeModelDownloader(.ready(URL(filePath: "/tmp/m")))
        let coordinator = AppCoordinator(
            environment: .test(model: model, downloader: downloader, appleIntelligence: .preparing),
            scheduleBackgroundRefresh: {})
        await coordinator.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.loadCalls == 0)
        #expect(downloader.resumeCalls == 0)
    }

    /// Without Pro the coach counts as unavailable, so SOS and check-in use short tips.
    @Test func coachAvailable_withoutPro_isFalse() {
        let environment = AppEnvironment.test(
            subscriptions: FakeSubscriptionService(status: .inactive), appleIntelligence: .ready)
        var values: [Bool] = []
        let subscription = environment.coachAvailable.sink { values.append($0) }
        #expect(values.last == false)
        subscription.cancel()
    }

    /// SOS and check-in point to Pro only where the coach could run.
    @Test func proMissing_onlyWhereTheModelFits() {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        var fits: [Bool] = []
        var tooSmall: [Bool] = []
        let a = AppEnvironment.test(subscriptions: subscriptions).proMissing.sink { fits.append($0) }
        let b = AppEnvironment.test(subscriptions: subscriptions, deviceFitsModel: false).proMissing.sink { tooSmall.append($0) }
        subscriptions.setStatus(.active)
        #expect(fits == [true, false])
        #expect(tooSmall == [false])
        a.cancel(); b.cancel()
    }

    /// SOS and check-in show the "short tips only" note and skip the AI unless the coach's model is there.
    @Test func appleReady_coachAvailable_withoutAnyDownload() {
        let environment = AppEnvironment.test(downloader: FakeModelDownloader(.notDownloaded), appleIntelligence: .ready)
        var values: [Bool] = []
        let subscription = environment.coachAvailable.sink { values.append($0) }
        #expect(values == [true])
        subscription.cancel()
    }

    @Test func appleUnsupported_coachAvailable_followsTheDownload() {
        let downloader = FakeModelDownloader(.notDownloaded)
        let environment = AppEnvironment.test(downloader: downloader, appleIntelligence: .unsupported)
        var values: [Bool] = []
        let subscription = environment.coachAvailable.sink { values.append($0) }
        downloader.subject.send(.ready(URL(filePath: "/tmp/m")))
        #expect(values == [false, true])
        subscription.cancel()
    }

    @Test func applePreparing_coachNotAvailable_evenWithGemmaOnDisk() {
        let environment = AppEnvironment.test(
            downloader: FakeModelDownloader(.ready(URL(filePath: "/tmp/m"))), appleIntelligence: .preparing)
        var values: [Bool] = []
        let subscription = environment.coachAvailable.sink { values.append($0) }
        #expect(values == [false])
        subscription.cancel()
    }

    /// The download service resumes on Wi-Fi by itself; with Apple's coach it must not get that signal.
    @Test func gemmaWiFi_onlyWhenGemmaIsOffered() {
        for (status, expected) in [(AppleIntelligenceStatus.ready, [Bool]()), (.preparing, []), (.turnedOff, [true]), (.unsupported, [true])] {
            var values: [Bool] = []
            let s = AppEnvironment.gemmaWiFi(appleIntelligence: status, live: Just(true).eraseToAnyPublisher()).sink { values.append($0) }
            #expect(values == expected, "\(status)")
            s.cancel()
        }
    }

    @Test func appleTurnedOff_launch_behavesAsToday() async throws {
        let downloader = FakeModelDownloader(.waitingForWiFi)
        let coordinator = AppCoordinator(
            environment: .test(downloader: downloader, appleIntelligence: .turnedOff), scheduleBackgroundRefresh: {})
        await coordinator.start()
        #expect(downloader.resumeCalls == 1)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(condition())
    }
}
