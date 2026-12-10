import Foundation

enum AppFlow: Equatable {
    case loading, onboarding, main, storageError
    /// A profile exists but no trial or subscription is active: the paywall, with crisis help.
    case locked
}

enum OnboardingStep: Hashable {
    case welcome, phase, quitDate, smokingHabits, reasons, triggers, paywall, notifications, modelDownload
}

/// What the person chose on the first onboarding step.
enum PhaseChoice: Equatable {
    case alreadyQuit(since: Date)
    case quitOn(Date)
}

enum MainTab: Hashable {
    case home, checkIn, settings
}

enum MainRoute: Hashable, Identifiable {
    case sos, slip, recoveryTimeline, milestones, about, licenses
    #if DEBUG
    case modelLab
    #endif

    var id: Self { self }
}
