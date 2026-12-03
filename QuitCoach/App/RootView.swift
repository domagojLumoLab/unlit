import Combine
import SwiftUI

/// Switches between onboarding and the main flow. Navigation state lives in the coordinators.
struct RootView: View {
    let coordinator: AppCoordinator

    var body: some View {
        switch coordinator.flow {
        case .loading: ProgressView()
        case .storageError:
            VStack(spacing: 16) {
                Text("Podaci trenutno nisu dostupni.")
                Button("Pokušaj ponovno") { Task { await coordinator.start() } }
            }
        case .onboarding:
            OnboardingFlowView(coordinator: coordinator.onboarding, viewModel: coordinator.onboardingViewModel)
        case .main: MainPlaceholderView(coordinator: coordinator.main, environment: coordinator.environment)
        }
    }
}

/// Placeholder until Tasks 11-13.
private struct MainPlaceholderView: View {
    @Bindable var coordinator: MainCoordinator
    let environment: AppEnvironment
    @State private var loader: HomeLoader?
    private var home: HomeViewModel? { loader?.viewModel }
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $coordinator.tab) {
            Tab("Početna", systemImage: "house", value: MainTab.home) {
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
            Tab("Prijava", systemImage: "checkmark.circle", value: MainTab.checkIn) {
                NavigationStack(path: $coordinator.checkInPath) {
                    Text("Prijava")
                        .navigationDestination(for: MainRoute.self) { destination($0) }
                }
            }
            Tab("Postavke", systemImage: "gearshape", value: MainTab.settings) {
                NavigationStack(path: $coordinator.settingsPath) {
                    VStack(spacing: 16) {
                        Text("Postavke")
                        #if DEBUG
                        Button("Model Lab") { coordinator.show(.modelLab) }
                        #endif
                    }
                    .navigationDestination(for: MainRoute.self) { destination($0) }
                }
            }
        }
        .task { await makeHome() }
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
                    onProfileChange: environment.onProfileChange
                )
                // Combine ↔ async: the real clock is a 1 Hz timer; tests drive the view model with a subject.
                viewModel.bind(clock: clock.eraseToAnyPublisher())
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
            regionCode: Locale.current.region?.identifier,
            modelState: environment.modelDownload.state.receive(on: DispatchQueue.main).eraseToAnyPublisher(),
            announcer: SOSView.announce, onClose: onClose
        ))
    }

    var body: some View {
        SOSView(viewModel: viewModel, breathing: breathing)
    }
}
