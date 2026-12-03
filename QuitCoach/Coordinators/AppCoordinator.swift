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
    @ObservationIgnored private let background: AnyPublisher<Void, Never>
    @ObservationIgnored private let isInBackground: () -> Bool
    @ObservationIgnored private let scheduleBackgroundRefresh: () -> Void
    @ObservationIgnored private var warmUp: AnyCancellable?
    @ObservationIgnored private var eveningRefresh: AnyCancellable?
    @ObservationIgnored private var lifecycle = Set<AnyCancellable>()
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
            .eraseToAnyPublisher(),
        background: AnyPublisher<Void, Never> = NotificationCenter.default
            .publisher(for: UIApplication.didEnterBackgroundNotification)
            .map { _ in () }
            .eraseToAnyPublisher(),
        isInBackground: @escaping () -> Bool = { false }
    ) {
        self.environment = environment
        self.clock = clock
        self.foreground = foreground
        self.background = background
        self.isInBackground = isInBackground
        let scheduler = environment.scheduler
        self.scheduleBackgroundRefresh = scheduleBackgroundRefresh ?? { scheduler.scheduleBackgroundRefresh() }
    }

    /// Decides the flow. A store or decode error is never read as "no profile": it blocks on
    /// `.storageError` (Retry re-runs this), so onboarding cannot overwrite a real profile and no
    /// refresh runs against an unreadable store.
    func start() async {
        if flow == .storageError { flow = .loading }
        // Launched in the background (e.g. for a background refresh): no model work until foreground.
        if isInBackground() { environment.coachService.suspend() }
        let profile: QuitProfile?
        do {
            profile = try await environment.profiles.load()
        } catch {
            Self.log.error("Loading the profile failed: \(String(describing: error))")
            flow = .storageError
            return
        }
        bindLaunchServicesOnce()
        // A download the person started (onboarding, Settings) and did not cancel picks up again.
        environment.modelDownload.resumeIfNeeded()
        flow = profile == nil ? .onboarding : .main
        // Notification permission and the first refresh wait for the end of onboarding.
        if profile != nil {
            scheduleBackgroundRefresh()
            let scheduler = environment.scheduler
            let evening = environment.eveningReminder
            let now = clock()
            Task { await scheduler.refresh(now: now) }
            Task { await evening.schedule() }
        }
    }

    private func bindLaunchServicesOnce() {
        guard !bound else { return }
        bound = true
        bindLifecycle()
        environment.scheduler.bindAutoRefresh(foreground: foreground, profileChanges: environment.profileChanges)
        startModelWarmUp()
        bindEveningReminder()
    }

    /// iOS refuses GPU work in the background. On background: every model run, the warm-up and the
    /// morning refresh are cancelled, and the coach stays off the model until the next foreground.
    /// Cancelled runs still leave through the coach's generation gate and `waitUntilIdle`, so the next
    /// generation never overlaps one that is still winding down. Morning messages already generated
    /// are stored (each as soon as it is made).
    private func bindLifecycle() {
        let coach = environment.coachService
        let scheduler = environment.scheduler
        // Combine ↔ async: app lifecycle notifications are a long-lived event stream; the background
        // event must act synchronously (before iOS suspends the app), so the sink cancels the async
        // work (model runs, warm-up, refresh tasks) directly instead of hopping into a new Task.
        // UIApplication posts these on the main thread.
        lifecycle = [
            background.sink { [weak self] _ in
                MainActor.assumeIsolated {
                    coach.suspend()
                    scheduler.cancelRefresh()
                    self?.warmUp = nil
                }
            },
            // Combine ↔ async: back in the foreground the coach may use the model again; the warm-up
            // is re-armed (it is a no-op once done) because a background cancel may have cut it short,
            // and an unfinished model download resumes (iOS drops it while the app is suspended).
            foreground.sink { [weak self] _ in
                MainActor.assumeIsolated {
                    coach.resume()
                    self?.startModelWarmUp()
                    self?.environment.modelDownload.resumeIfNeeded()
                }
            },
        ]
    }

    /// Re-adds the evening reminder on every foreground once the main flow is on screen. If the person
    /// allowed notifications in iOS Settings meanwhile, it comes back here; scheduling is idempotent
    /// (one `evening-daily` request) and a no-op while notifications are denied.
    private func bindEveningReminder() {
        // Combine ↔ async: the foreground notification is a long-lived stream; each event hops into
        // async because scheduling suspends on the notification centre.
        eveningRefresh = foreground.sink { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self, self.flow == .main else { return }
                await self.environment.eveningReminder.schedule()
            }
        }
    }

    /// Onboarding's view model, wired to `onboarding` (its `onFinish` calls `finishOnboarding`).
    /// Created once so the coordinator's callback always points at the live view model.
    @ObservationIgnored private(set) lazy var onboardingViewModel = OnboardingViewModel(
        coordinator: onboarding,
        download: environment.modelDownload,
        notifications: environment.notifications,
        finishOnboarding: { [weak self] profile in await self?.finishOnboarding(profile) ?? false }
    )

    /// Returns `false` when the profile could not be saved; the flow then stays on onboarding.
    @discardableResult
    func finishOnboarding(_ profile: QuitProfile) async -> Bool {
        do {
            try await environment.profiles.save(profile)
        } catch {
            Self.log.error("Saving the profile failed: \(String(describing: error))")
            return false
        }
        environment.publishProfileChange(profile)
        flow = .main
        scheduleBackgroundRefresh()
        await environment.scheduler.refresh(now: clock())
        await environment.eveningReminder.schedule()
        return true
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
