import Combine
import SwiftUI

/// The main tabs: Home, Check-in, Settings. Each tab has its own navigation stack (see `MainCoordinator`).
struct MainTabsView: View {
    @Bindable var coordinator: MainCoordinator
    let environment: AppEnvironment
    @State private var loader: HomeLoader?
    @State private var checkIn: CheckInViewModel
    @State private var settings: SettingsViewModel
    private var home: HomeViewModel? { loader?.viewModel }

    init(coordinator: MainCoordinator, environment: AppEnvironment) {
        self.coordinator = coordinator
        self.environment = environment
        let regionCode = Locale.current.region?.identifier
        // The download state publishes from the main actor; the view models expect the main queue.
        let modelState = environment.modelDownload.state.receive(on: DispatchQueue.main).eraseToAnyPublisher()
        let coachAvailable = environment.coachAvailable.receive(on: DispatchQueue.main).eraseToAnyPublisher()
        _checkIn = State(initialValue: CheckInViewModel(
            coach: environment.coachService, profiles: environment.profiles, journal: environment.journal,
            catalog: environment.catalog, regionCode: regionCode, language: environment.language,
            aiAvailable: coachAvailable,
            proMissing: environment.proMissing.receive(on: DispatchQueue.main).eraseToAnyPublisher(),
            announcer: SOSView.announce,
            afterCoachWarmed: environment.afterCoachWarmed
        ))
        let scheduler = environment.scheduler
        _settings = State(initialValue: SettingsViewModel(
            profiles: environment.profiles, journal: environment.journal, reminders: environment.reminders,
            eveningReminder: environment.eveningReminder, notifications: environment.notifications,
            modelDownload: environment.modelDownload, modelState: modelState,
            onMorningTimeChange: { scheduler.morningTime = $0 },
            onRoute: { [coordinator] in coordinator.show($0) },
            onProfileChange: environment.onProfileChange,
            unloadModel: { [coach = environment.coachService] in await coach.unloadModel() },
            subscriptions: environment.subscriptions,
            offersPro: environment.deviceFitsModel,
            appleIntelligence: environment.appleIntelligence,
            milestoneNotifier: environment.milestoneNotifier,
            testMessage: { [coach = environment.coachService] in
                await scheduler.todayMessage(now: Date(), allowAI: coach.isWarm).text
            }
        ))
    }
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $coordinator.tab) {
            Tab(String(localized: "Home"), systemImage: "house", value: MainTab.home) {
                NavigationStack(path: $coordinator.homePath) {
                    Group {
                        if let home {
                            HomeView(viewModel: home)
                        } else if case .failed = loader?.state {
                            VStack(spacing: 16) {
                                Text("Your data is not available right now.")
                                Button("Try again") { Task { await loader?.load() } }
                            }
                        } else {
                            ProgressView()
                        }
                    }
                    .navigationDestination(for: MainRoute.self) { destination($0) }
                }
            }
            Tab(String(localized: "Check-in"), systemImage: "checkmark.circle", value: MainTab.checkIn) {
                NavigationStack(path: $coordinator.checkInPath) {
                    CheckInView(viewModel: checkIn)
                        .navigationDestination(for: MainRoute.self) { destination($0) }
                }
            }
            Tab(String(localized: "Settings"), systemImage: "gearshape", value: MainTab.settings) {
                NavigationStack(path: $coordinator.settingsPath) {
                    SettingsView(viewModel: settings)
                        .navigationDestination(for: MainRoute.self) { destination($0) }
                }
            }
        }
        .task { await makeHome() }
        // Over every tab, below the SOS cover: a celebration that comes while SOS is open waits there,
        // not dismissed, until SOS closes. While a slip is being logged it is held back entirely.
        .overlay {
            if let home, let celebration = home.celebration, coordinator.canCelebrate {
                MilestoneCelebrationView(
                    celebration: celebration, currencyCode: home.profile.currencyCode,
                    onContinue: { withAnimation { home.dismissCelebration() } })
                .transition(.opacity)
            }
        }
        .fullScreenCover(item: $coordinator.sheet) { _ in
            SOSSession(environment: environment, onClose: { coordinator.dismiss() })
        }
    }

    /// Builds the loader and starts it; the clock is the 1 Hz timer.
    private func makeHome() async {
        if loader == nil {
            let scheduler = environment.scheduler
            let clock = clock
            loader = HomeLoader(profiles: environment.profiles) { [coordinator, environment] profile in
                let viewModel = HomeViewModel(
                    profile: profile, profiles: environment.profiles, journal: environment.journal,
                    catalog: environment.catalog, language: environment.language,
                    // Home never starts an AI generation: stored message or template only.
                    todayMessage: { await scheduler.todayMessage(now: $0, allowAI: false, useStored: $1) },
                    onRoute: { coordinator.show($0) },
                    onProfileChange: environment.onProfileChange,
                    milestones: environment.milestoneMemory,
                    onOpenCheckIn: { coordinator.tab = .checkIn }
                )
                // Combine ↔ async: the real clock is a 1 Hz timer; tests drive the view model with a subject.
                viewModel.bind(clock: clock.eraseToAnyPublisher())
                // Relapse mode, currency and quit date changed in Settings reach Home through this stream.
                viewModel.bind(profileChanges: environment.profileChanges)
                // A message saved for today after Home loaded (refresh, AI text) shows without a restart.
                viewModel.bind(messagesSaved: scheduler.messagesSaved)
                return viewModel
            }
        }
        await loader?.load()
    }

    @ViewBuilder
    private func destination(_ route: MainRoute) -> some View {
        switch route {
        case .slip:
            if let home { SlipSheet(viewModel: home) }
        case .recoveryTimeline:
            if let home {
                RecoveryTimelineView(
                    facts: home.catalog.facts, hoursSmokeFree: home.snapshot.hoursSmokeFree, language: home.language
                )
            }
        case .milestones:
            if let home { MilestonesView(rows: home.milestoneRows, streak: home.weekStreak) }
        case .about:
            AboutView(content: AboutContent.load(), onOpenLicenses: { coordinator.show(.licenses) })
        case .licenses:
            OpenSourceLicensesView(packages: OpenSourceLicenses.packages)
        case .settingsTriggers:
            TriggersSettingsView(viewModel: settings)
        case .settingsQuitDate:
            QuitDateSettingsView(viewModel: settings)
        case .settingsPro:
            ProSettingsView(viewModel: settings)
        case .settingsPrivacy:
            PrivacySettingsView()
        case .settingsFeedback:
            FeedbackSettingsView()
        default:
            fallbackDestination(route)
        }
    }

    @ViewBuilder
    private func fallbackDestination(_ route: MainRoute) -> some View {
        #if DEBUG
        if route == .modelLab { ModelLabDestination() } else { Text(String(describing: route)) }
        #else
        Text(String(describing: route))
        #endif
    }
}

#if DEBUG
private struct ModelLabDestination: View {
    var body: some View {
        ModelLabView(viewModel: ModelLabViewModel(model: MLXCoachModel(
            modelID: "mlx-community/gemma-4-e2b-it-4bit",
            modelDirectory: URL.applicationSupportDirectory.appending(path: "Models")
        )))
    }
}
#endif

/// One SOS session: a fresh view model every time the cover opens, so the crisis lock resets.
private struct SOSSession: View {
    @State private var viewModel: SOSViewModel
    @State private var breathing = BreathingViewModel()

    init(environment: AppEnvironment, onClose: @escaping () -> Void) {
        _viewModel = State(initialValue: SOSViewModel(
            coach: environment.coachService, catalog: environment.catalog,
            regionCode: Locale.current.region?.identifier, language: environment.language,
            aiAvailable: environment.coachAvailable.receive(on: DispatchQueue.main).eraseToAnyPublisher(),
            proMissing: environment.proMissing.receive(on: DispatchQueue.main).eraseToAnyPublisher(),
            announcer: SOSView.announce, afterCoachWarmed: environment.afterCoachWarmed, onClose: onClose
        ))
    }

    var body: some View {
        SOSView(viewModel: viewModel, breathing: breathing)
    }
}
