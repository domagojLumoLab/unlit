import Combine
import SwiftUI

/// Switches between onboarding and the main flow. Navigation state lives in the coordinators.
struct RootView: View {
    let coordinator: AppCoordinator
    @State private var introDone = false

    var body: some View {
        // A ZStack, not an overlay: an overlay takes the size of what is under it, which while
        // loading is only a small spinner.
        ZStack {
            content.tint(Theme.Colors.primary)
            if !introDone {
                LaunchIntroView(flow: coordinator.flow) {
                    withAnimation(.easeOut(duration: 0.35)) { introDone = true }
                }
                .transition(.opacity)
            }
        }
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
        case .main: MainTabsView(coordinator: coordinator.main, environment: coordinator.environment)
        }
    }
}
