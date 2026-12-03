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
        case .onboarding: OnboardingPlaceholderView(coordinator: coordinator.onboarding)
        case .main: MainPlaceholderView(coordinator: coordinator.main)
        }
    }
}

/// Placeholder until Task 10.
private struct OnboardingPlaceholderView: View {
    @Bindable var coordinator: OnboardingCoordinator

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            step(.phase)
                .navigationDestination(for: OnboardingStep.self) { step($0) }
        }
    }

    private func step(_ step: OnboardingStep) -> some View {
        VStack(spacing: 16) {
            Text("Onboarding: \(String(describing: step))")
            Button("Dalje") { coordinator.next(from: step, choice: step == .phase ? .quitOn(.now) : nil) }
        }
    }
}

/// Placeholder until Tasks 11-13.
private struct MainPlaceholderView: View {
    @Bindable var coordinator: MainCoordinator

    var body: some View {
        TabView(selection: $coordinator.tab) {
            Tab("Početna", systemImage: "house", value: MainTab.home) {
                NavigationStack(path: $coordinator.homePath) {
                    VStack(spacing: 16) {
                        Text("Početna")
                        Button("SOS") { coordinator.show(.sos) }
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
        .fullScreenCover(item: $coordinator.sheet) { _ in
            VStack(spacing: 16) {
                Text("SOS")
                Button("Zatvori") { coordinator.dismiss() }
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: MainRoute) -> some View {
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
