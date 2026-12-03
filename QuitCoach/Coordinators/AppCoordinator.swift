import Combine
import Foundation
import Observation
import os
import UIKit

/// Root coordinator: decides between onboarding and the main flow and wires launch-time services.
@MainActor
@Observable
final class AppCoordinator {
    var flow: AppFlow = .loading
    let onboarding = OnboardingCoordinator()
    let main = MainCoordinator()

    @ObservationIgnored let environment: AppEnvironment
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private let foreground: AnyPublisher<Void, Never>
    @ObservationIgnored private let scheduleBackgroundRefresh: () -> Void
    @ObservationIgnored private var warmUp: AnyCancellable?
    @ObservationIgnored private var bound = false
    @ObservationIgnored private var started = false
    private nonisolated static let log = Logger(subsystem: "com.lumolab.quitcoach", category: "app")

    init(
        environment: AppEnvironment,
        clock: @escaping () -> Date = { Date() },
        scheduleBackgroundRefresh: (() -> Void)? = nil,
        foreground: AnyPublisher<Void, Never> = NotificationCenter.default
            .publisher(for: UIApplication.willEnterForegroundNotification)
            .map { _ in () }
            .eraseToAnyPublisher()
    ) {
        self.environment = environment
        self.clock = clock
        self.foreground = foreground
        let scheduler = environment.scheduler
        self.scheduleBackgroundRefresh = scheduleBackgroundRefresh ?? { scheduler.scheduleBackgroundRefresh() }
        onboarding.onFinish = { Self.log.info("Onboarding finished; profile assembly arrives in Task 10") }
    }

    /// Decides the flow. A store or decode error is never read as "no profile": it blocks on
    /// `.storageError` (Retry re-runs this), so onboarding cannot overwrite a real profile and no
    /// refresh runs against an unreadable store.
    func start() async {
        if flow == .storageError { flow = .loading }
        let profile: QuitProfile?
        do {
            profile = try await environment.profiles.load()
        } catch {
            Self.log.error("Loading the profile failed: \(String(describing: error))")
            flow = .storageError
            return
        }
        bindLaunchServicesOnce()
        flow = profile == nil ? .onboarding : .main
        // Notification permission and the first refresh wait for the end of onboarding.
        if profile != nil {
            scheduleBackgroundRefresh()
            let scheduler = environment.scheduler
            let now = clock()
            Task { await scheduler.refresh(now: now) }
        }
    }

    private func bindLaunchServicesOnce() {
        guard !bound else { return }
        bound = true
        environment.scheduler.bindAutoRefresh(foreground: foreground, profileChanges: environment.profileChanges)
        startModelWarmUp()
    }

    func finishOnboarding(_ profile: QuitProfile) async {
        do {
            try await environment.profiles.save(profile)
        } catch {
            Self.log.error("Saving the profile failed: \(String(describing: error))")
            return
        }
        environment.publishProfileChange(profile)
        flow = .main
        scheduleBackgroundRefresh()
        await environment.scheduler.refresh(now: clock())
    }

    /// Warms the model up in the background as soon as it is on disk (at launch when it already
    /// is), so the first SOS reply is fast. Without a ready model the app simply works without AI.
    private func startModelWarmUp() {
        let coach = environment.coachService
        // Combine ↔ async: the download state is a long-lived stream (it replays `.ready` at
        // launch and emits it later when a download finishes); the first `.ready` hops into async
        // because `prepare()` suspends on the model load.
        warmUp = environment.modelDownload.state
            .filter { if case .ready = $0 { true } else { false } }
            .first()
            .sink { @Sendable _ in
                Task(priority: .utility) { await coach.prepare() }
            }
    }
}
