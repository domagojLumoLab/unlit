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
        // services, so a launch without Pro leaves the coach off.
        await environment.subscriptions.refresh()
        if !hasPro { environment.coachService.suspend() }
        bindLaunchServicesOnce()
        // A download the person started (onboarding, Settings) and did not cancel picks up again.
        if hasPro { resumeModelDownload() }
        flow = profile == nil ? .onboarding : .main
        // Notification permission and the first refresh wait for the end of onboarding.
        if profile != nil {
            scheduleBackgroundRefresh()
            let scheduler = environment.scheduler
            let evening = environment.eveningReminder
            let now = clock()
            // Templates only: the model loads when SOS or the check-in opens (loading it here stuttered the app).
            Task { await scheduler.refresh(now: now, allowAI: false) }
            Task { await evening.schedule() }
            scheduleMilestones(profile)
        }
    }

    private func bindLaunchServicesOnce() {
        guard !bound else { return }
        bound = true
        bindLifecycle()
        environment.scheduler.bindAutoRefresh(foreground: foreground, profileChanges: environment.profileChanges)
        bindEveningReminder()
        bindMilestones()
        bindSubscription()
    }

    // MARK: - Unlit Pro

    /// Pro is the AI coach. Everything else (reminders, milestones, SOS, check-in) is free.
    /// `unknown` (before the first check) counts as Pro, so nothing is switched off by mistake.
    private var hasPro: Bool { environment.subscriptions.currentStatus != .inactive }

    /// Combine ↔ async: the subscription status is a long-lived stream (expiry, renewal, a purchase on
    /// another device can come at any time); each change turns the coach's model off or on at once.
    /// The services publish on the main actor.
    private func bindSubscription() {
        subscriptionWatch = environment.subscriptions.status.sink { [weak self] status in
            MainActor.assumeIsolated {
                guard let self else { return }
                if status == .inactive { self.turnCoachOff() }
                if status == .active { self.turnCoachOn() }
            }
        }
    }

    /// Without Pro: the coach answers with short tips and templates, and the model is unloaded.
    /// Reminders, milestones and the person's data are untouched.
    private func turnCoachOff() {
        let coach = environment.coachService
        coach.suspend()
        Task { await coach.unloadModel() }
    }

    private func turnCoachOn() {
        // In the background (a renewal delivered to a background launch): no GPU work and no download
        // now; the foreground handler starts them.
        guard !isInBackground(), flow == .main || flow == .onboarding else { return }
        environment.coachService.resume()
        resumeModelDownload()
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
                    // Blocks until the model has really stopped: GPU work is allowed only until this
                    // handler returns. Bounded well below the time iOS gives the handler (about 5 s).
                    coach.suspendAndWaitUntilIdle(timeout: .seconds(3))
                }
            },
            // Combine ↔ async: back in the foreground the coach may use the model again (SOS and the
            // check-in load it when opened), and an unfinished model download resumes (iOS drops it
            // while the app is suspended).
            foreground.sink { [weak self] _ in
                MainActor.assumeIsolated {
                    // An expiry creates no transaction update, so the status is re-read on every
                    // foreground; a change turns the coach off or on through `bindSubscription`.
                    if let subscriptions = self?.environment.subscriptions {
                        Task { await subscriptions.refresh() }
                    }
                    // Without Pro the coach stays off and nothing is downloaded.
                    guard self?.hasPro == true else { return }
                    coach.resume()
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
        makePaywall: { [unowned self] onUnlocked in
            PaywallViewModel(subscriptions: self.environment.subscriptions, onUnlocked: onUnlocked, onNotNow: onUnlocked)
        },
        offersPro: environment.deviceFitsModel,
        appleIntelligence: environment.appleIntelligence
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
        await environment.scheduler.refresh(now: clock(), allowAI: environment.coachService.isWarm)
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
}
