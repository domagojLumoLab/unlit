import Testing
import Foundation
import Combine
@testable import QuitCoach

@MainActor
final class FakeModelDownloader: ModelDownloading {
    let subject: CurrentValueSubject<ModelState, Never>
    init(_ state: ModelState = .notDownloaded) { subject = CurrentValueSubject(state) }
    var state: AnyPublisher<ModelState, Never> { subject.eraseToAnyPublisher() }
    func start() {}
    func cancel() {}
    func deleteModel() throws {}
}

extension AppEnvironment {
    /// Environment with fakes: in-memory store, fake notification centre, scripted model.
    static func test(
        profile: QuitProfile? = nil,
        center: FakeNotificationCenter = FakeNotificationCenter(),
        model: ScriptedCoachModel = ScriptedCoachModel(tokens: ["ok"]),
        downloader: FakeModelDownloader = FakeModelDownloader()
    ) -> AppEnvironment {
        let store = InMemoryStore(profile: profile)
        let catalog = ContentCatalog()
        let coach = CoachService(
            model: model, catalog: catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE"
        )
        return AppEnvironment(
            profiles: store, journal: store, messages: store, notifications: center,
            catalog: catalog, language: .en, coachService: coach, modelDownload: downloader,
            defaults: UserDefaults(suiteName: "coordinator-tests-\(UUID().uuidString)")!
        )
    }
}

@MainActor
struct CoordinatorTests {
    static let profile = QuitProfile(
        phase: .quit, streakStart: Date(timeIntervalSince1970: 1_796_000_000), cigarettesPerDay: 20,
        cigarettesPerPack: 20, packPrice: 6, currencyCode: "EUR"
    )

    @Test func start_noProfile_showsOnboarding() async {
        let center = FakeNotificationCenter()
        let coordinator = AppCoordinator(environment: .test(center: center))
        await coordinator.start()
        #expect(coordinator.flow == .onboarding)
        // No refresh (and so no permission request) before onboarding has finished.
        #expect(center.removeAllCalls == 0)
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
        #expect(center.removeAllCalls >= 1)
        #expect(!center.items.isEmpty)
        sub.cancel()
    }

    @Test func onboarding_alreadyQuit_skipsQuitDate() {
        let coordinator = OnboardingCoordinator()
        coordinator.next(from: .phase, choice: .alreadyQuit(since: .now))
        #expect(coordinator.path == [.smokingHabits])
        coordinator.next(from: .smokingHabits, choice: nil)
        coordinator.next(from: .reasons, choice: nil)
        coordinator.next(from: .notifications, choice: nil)
        #expect(coordinator.path == [.smokingHabits, .reasons, .notifications, .modelDownload])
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

    @Test func main_showSOS_setsSheet() {
        let coordinator = MainCoordinator()
        coordinator.show(.sos)
        #expect(coordinator.sheet == .sos)
        #expect(coordinator.path.isEmpty)
        coordinator.dismiss()
        #expect(coordinator.sheet == nil)
    }

    @Test func main_showPushRoute_appendsToPath() {
        let coordinator = MainCoordinator()
        coordinator.show(.about)
        #expect(coordinator.path == [.about])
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(condition())
    }
}
