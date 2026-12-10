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
    @ObservationIgnored private var milestoneRefresh: AnyCancellable?
    @ObservationIgnored private var milestoneTask: Task<Void, Never>?
    @ObservationIgnored private var subscriptionWatch: AnyCancellable?
    @ObservationIgnored private var lifecycle = Set<AnyCancellable>()
    @ObservationIgnored private var bound = false
    @ObservationIgnored private var started = false
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "app")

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
        // Read from the device's StoreKit cache, so this works offline and is quick. Before the launch
        // services, so a locked launch never starts the model warm-up.
        await environment.subscriptions.refresh()
        bindLaunchServicesOnce()
        if profile != nil, environment.subscriptions.currentStatus == .inactive {
            lock()
            return
        }
        // A download the person started (onboarding, Settings) and did not cancel picks up again.
        resumeModelDownload()
        flow = profile == nil ? .onboarding : .main
        // Notification permission and the first refresh wait for the end of onboarding.
        if profile != nil {
            scheduleBackgroundRefresh()
            let scheduler = environment.scheduler
            let evening = environment.eveningReminder
            let now = clock()
            Task { await scheduler.refresh(now: now) }
            Task { await evening.schedule() }
            scheduleMilestones(profile)
        }
    }

    private func bindLaunchServicesOnce() {
        guard !bound else { return }
        bound = true
        bindLifecycle()
        environment.scheduler.bindAutoRefresh(foreground: foreground, profileChanges: environment.profileChanges)
        startModelWarmUp()
        bindEveningReminder()
        bindMilestones()
        bindSubscription()
    }

    // MARK: - Subscription lock

    /// Combine ↔ async: the subscription status is a long-lived stream (expiry, renewal, a purchase on
    /// another device can come at any time); each change switches the flow synchronously.
    /// The services publish on the main actor.
    private func bindSubscription() {
        subscriptionWatch = environment.subscriptions.status.sink { [weak self] status in
            MainActor.assumeIsolated {
                guard let self else { return }
                if status == .inactive, self.flow == .main { self.lock() }
                if status == .active, self.flow == .locked { self.unlock() }
            }
        }
    }

    /// Everything stops except the paywall and its crisis help; the data stays. The model is unloaded,
    /// and a fresh paywall is shown (no state left over from an earlier purchase).
    private func lock() {
        paywallViewModel = makePaywallViewModel(onUnlocked: {})
        flow = .locked
        warmUp = nil
        let coach = environment.coachService
        coach.suspend()
        environment.scheduler.cancelRefresh()
        let notifications = environment.notifications
        Task {
            await notifications.removeAll(prefix: MorningMessageScheduler.idPrefix)
            await notifications.removeAll(prefix: EveningReminder.idPrefix)
            await notifications.removeAll(prefix: MilestoneNotifier.idPrefix)
            await coach.unloadModel()
        }
    }

    private func unlock() {
        flow = .main
        // In the background (a renewal delivered to a background launch): no GPU work and no download
        // now; the foreground handler starts them.
        if !isInBackground() {
            environment.coachService.resume()
            startModelWarmUp()
            resumeModelDownload()
        }
        scheduleBackgroundRefresh()
        let scheduler = environment.scheduler
        let evening = environment.eveningReminder
        let now = clock()
        Task { await scheduler.refresh(now: now) }
        Task { await evening.schedule() }
        Task { await self.scheduleMilestonesFromStore() }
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
                    scheduler.cancelRefresh()
                    self?.warmUp = nil
                    // Blocks until the model has really stopped: GPU work is allowed only until this
                    // handler returns. Bounded well below the time iOS gives the handler (about 5 s).
                    coach.suspendAndWaitUntilIdle(timeout: .seconds(3))
                }
            },
            // Combine ↔ async: back in the foreground the coach may use the model again; the warm-up
            // is re-armed (it is a no-op once done) because a background cancel may have cut it short,
            // and an unfinished model download resumes (iOS drops it while the app is suspended).
            foreground.sink { [weak self] _ in
                MainActor.assumeIsolated {
                    // An expiry creates no transaction update, so the status is re-read on every
                    // foreground; a change locks or unlocks through `bindSubscription`.
                    if let subscriptions = self?.environment.subscriptions {
                        Task { await subscriptions.refresh() }
                    }
                    // Locked: the coach stays off and nothing is downloaded.
                    guard self?.flow != .locked else { return }
                    coach.resume()
                    self?.startModelWarmUp()
                    self?.resumeModelDownload()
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
                await self.scheduleMilestonesFromStore()
            }
        }
    }

    /// Milestone notifications follow the milestone start: a restart or a new quit date replaces them.
    private func bindMilestones() {
        // Combine ↔ async: profile changes are a long-lived stream; scheduling suspends on the
        // notification centre, so each change hops into a task. The environment publishes on the main actor.
        milestoneRefresh = environment.profileChanges.sink { [weak self] profile in
            MainActor.assumeIsolated {
                guard let self, self.flow == .main else { return }
                self.scheduleMilestones(profile)
            }
        }
    }

    /// Each scheduling removes and re-adds every milestone request, so two must never interleave (an
    /// older start's requests could outlive a restart). They run one after another, the newest last.
    @discardableResult
    private func enqueueMilestones(_ profile: @escaping @MainActor () async -> QuitProfile?) -> Task<Void, Never> {
        let previous = milestoneTask
        let notifier = environment.milestoneNotifier
        let clock = clock
        let task = Task { @MainActor in
            await previous?.value
            await notifier.schedule(profile: await profile(), now: clock())
        }
        milestoneTask = task
        return task
    }

    private func scheduleMilestones(_ profile: QuitProfile?) {
        enqueueMilestones { profile }
    }

    private func scheduleMilestonesFromStore() async {
        let profiles = environment.profiles
        await enqueueMilestones { (try? await profiles.load()) ?? nil }.value
    }

    /// Onboarding's view model, wired to `onboarding` (its `onFinish` calls `finishOnboarding`).
    /// Created once so the coordinator's callback always points at the live view model.
    @ObservationIgnored private(set) lazy var onboardingViewModel = OnboardingViewModel(
        coordinator: onboarding,
        download: environment.modelDownload,
        notifications: environment.notifications,
        finishOnboarding: { [weak self] profile in await self?.finishOnboarding(profile) ?? false },
        subscriptions: environment.subscriptions,
        // The coordinator owns this view model, so it always outlives it.
        makePaywall: { [unowned self] onUnlocked in self.makePaywallViewModel(onUnlocked: onUnlocked) },
        appleIntelligence: environment.appleIntelligence
    )

    /// The locked screen's paywall, made fresh on every `lock()`. Unlocking needs no callback:
    /// `bindSubscription` switches the flow.
    private(set) var paywallViewModel: PaywallViewModel?

    private func makePaywallViewModel(onUnlocked: @escaping @MainActor () -> Void) -> PaywallViewModel {
        PaywallViewModel(
            subscriptions: environment.subscriptions, showsAICoach: environment.deviceFitsModel,
            onUnlocked: onUnlocked)
    }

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
        // The trial can end (or be refunded) during onboarding; the status stream would not repeat it.
        if environment.subscriptions.currentStatus == .inactive {
            lock()
            return true
        }
        flow = .main
        scheduleBackgroundRefresh()
        await environment.scheduler.refresh(now: clock())
        await environment.eveningReminder.schedule()
        await enqueueMilestones { profile }.value
        return true
    }

    /// Picks up a Gemma download the person started and did not cancel, only where Gemma runs the coach:
    /// with Apple's model ready or getting ready, an old download is left as it is.
    private func resumeModelDownload() {
        guard environment.appleIntelligence.offersGemmaDownload else { return }
        environment.modelDownload.resumeIfNeeded()
    }

    /// Warms the model up in the background as soon as it is on disk (at launch when it already
    /// is), so the first SOS reply is fast. Without a ready model the app simply works without AI.
    private func startModelWarmUp() {
        let coach = environment.coachService
        switch environment.appleIntelligence {
        case .ready:
            // Apple's model is already on the phone: no download to wait for.
            guard environment.subscriptions.currentStatus != .inactive else { return }
            Task(priority: .utility) { await coach.prepare() }
            return
        case .preparing:
            // The coach uses templates until the next launch (`AppEnvironment.live()` picks the model once).
            return
        case .turnedOff, .unsupported:
            break
        }
        // Combine ↔ async: the download state is a long-lived stream (it replays `.ready` at
        // launch and emits it later when a download finishes); the first `.ready` hops into async
        // because `prepare()` suspends on the model load.
        warmUp = environment.modelDownload.state
            .filter { if case .ready = $0 { true } else { false } }
            .first()
            .sink { [weak self] _ in
                // Locked meanwhile: no model load.
                guard self?.environment.subscriptions.currentStatus != .inactive else { return }
                Task(priority: .utility) { await coach.prepare() }
            }
    }
}
