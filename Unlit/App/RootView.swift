import Combine
import SwiftUI

/// Switches between onboarding and the main flow. Navigation state lives in the coordinators.
struct RootView: View {
    let coordinator: AppCoordinator

    var body: some View {
        content
            .tint(Theme.Colors.primary)
            .overlay { LaunchSplash(ready: coordinator.flow != .loading) }
    }

    @ViewBuilder private var content: some View {
        switch coordinator.flow {
        case .loading: ProgressView()
        case .storageError:
            VStack(spacing: 16) {
                Text("Your data is not available right now.")
                Button("Try again") { Task { await coordinator.start() } }
            }
        case .onboarding:
            OnboardingFlowView(coordinator: coordinator.onboarding, viewModel: coordinator.onboardingViewModel)
        case .locked:
            if let paywall = coordinator.paywallViewModel {
                NavigationStack { PaywallView(viewModel: paywall) }
            }
        case .main: MainTabsView(coordinator: coordinator.main, environment: coordinator.environment)
        }
    }
}
