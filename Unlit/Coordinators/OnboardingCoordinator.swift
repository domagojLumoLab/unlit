import Observation

/// Owns the onboarding `NavigationStack` path. `.phase` is the root and is not in `path`.
@MainActor
@Observable
final class OnboardingCoordinator {
    var path: [OnboardingStep] = []
    /// Called when the last step is done; the app coordinator saves the profile (wired in Task 10).
    @ObservationIgnored var onFinish: (() -> Void)?

    /// `choice` is only read on the `.phase` step: someone who already quit skips the quit date.
    /// `skipsPaywall` is only read on the `.triggers` step: an active trial or subscription (e.g. after a
    /// reinstall), or a phone that cannot run the AI coach, skips the Pro offer.
    func next(from step: OnboardingStep, choice: PhaseChoice?, skipsPaywall: Bool = false) {
        switch step {
        case .welcome: path.append(.phase)
        case .phase:
            if case .alreadyQuit = choice { path.append(.smokingHabits) } else { path.append(.quitDate) }
        case .quitDate: path.append(.smokingHabits)
        case .smokingHabits: path.append(.reasons)
        case .reasons: path.append(.triggers)
        case .triggers: path.append(skipsPaywall ? .notifications : .paywall)
        case .paywall: path.append(.notifications)
        case .notifications: path.append(.modelDownload)
        case .modelDownload: onFinish?()
        }
    }
}
