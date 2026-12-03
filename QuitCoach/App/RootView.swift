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
    @State private var home: HomeViewModel?
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $coordinator.tab) {
            Tab("Početna", systemImage: "house", value: MainTab.home) {
                NavigationStack(path: $coordinator.homePath) {
                    Group {
                        if let home { HomeView(viewModel: home) } else { ProgressView() }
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
            VStack(spacing: 16) {
                Text("SOS")
                Button("Zatvori") { coordinator.dismiss() }
            }
        }
    }

    /// Loads the profile and builds the Home view model; the clock is the 1 Hz timer.
    private func makeHome() async {
        guard home == nil, let profile = try? await environment.profiles.load() else { return }
        let scheduler = environment.scheduler
        let viewModel = HomeViewModel(
            profile: profile, profiles: environment.profiles, journal: environment.journal,
            catalog: environment.catalog, language: environment.language,
            todayMessage: { await scheduler.todayMessage(now: $0) },
            onRoute: { [coordinator] in coordinator.show($0) },
            onProfileChange: environment.onProfileChange
        )
        await viewModel.load()
        // Combine ↔ async: the real clock is a 1 Hz timer; tests drive the view model with a subject.
        viewModel.bind(clock: clock.eraseToAnyPublisher())
        home = viewModel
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
