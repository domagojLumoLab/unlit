import SwiftUI
import UIKit

/// The onboarding `NavigationStack`; the path lives in the coordinator.
struct OnboardingFlowView: View {
    @Bindable var coordinator: OnboardingCoordinator
    let viewModel: OnboardingViewModel

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            WelcomeView(viewModel: viewModel)
                .navigationDestination(for: OnboardingStep.self) { step in
                    switch step {
                    case .welcome: WelcomeView(viewModel: viewModel)
                    case .phase: PhaseView(viewModel: viewModel)
                    case .quitDate: QuitDateView(viewModel: viewModel)
                    case .smokingHabits: SmokingHabitsView(viewModel: viewModel)
                    case .reasons: ReasonsView(viewModel: viewModel)
                    case .triggers: TriggersView(viewModel: viewModel)
                    case .paywall: PaywallView(viewModel: viewModel.paywall)
                    case .notifications: NotificationsView(viewModel: viewModel)
                    case .modelDownload: ModelDownloadView(viewModel: viewModel)
                    }
                }
        }
    }
}

/// Shared layout: calm title, a short line of explanation, content and one primary action.
struct OnboardingPage<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer
    /// The footer (Continue) is hidden while the keyboard is up, so it does not ride up with it; the
    /// keyboard's Done button closes the keyboard and brings it back.
    @State private var keyboardShown = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).font(.largeTitle.bold()).foregroundStyle(Theme.Colors.textPrimary)
                Text(subtitle).font(.body).foregroundStyle(Theme.Colors.textSecondary)
                content
            }
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .warmScreenBackground()
        .safeAreaInset(edge: .bottom) {
            if !keyboardShown {
                VStack(spacing: 12) { footer }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(.bar)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardShown = false
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrimaryButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(WarmPrimaryButtonStyle())
        .disabled(!enabled)
    }
}

struct HintText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
    }
}
