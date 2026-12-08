import SwiftUI

/// The onboarding `NavigationStack`; the path lives in the coordinator.
struct OnboardingFlowView: View {
    @Bindable var coordinator: OnboardingCoordinator
    let viewModel: OnboardingViewModel

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            PhaseView(viewModel: viewModel)
                .navigationDestination(for: OnboardingStep.self) { step in
                    switch step {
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
        .tint(OnboardingStyle.accent)
    }
}

enum OnboardingStyle {
    static let accent = Color(red: 0.25, green: 0.50, blue: 0.48)
}

/// Shared layout: calm title, a short line of explanation, content and one primary action.
struct OnboardingPage<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(title).font(.largeTitle.bold())
                Text(subtitle).font(.body).foregroundStyle(.secondary)
                content
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) { footer }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(.bar)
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
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!enabled)
    }
}

struct HintText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }
}
