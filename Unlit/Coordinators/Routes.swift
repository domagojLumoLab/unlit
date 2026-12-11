import Foundation

enum AppFlow: Equatable {
    case loading, onboarding, main, storageError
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
    /// Settings pages, so the main Settings list stays short.
    case settingsTriggers, settingsQuitDate, settingsPro, settingsPrivacy, settingsFeedback
    #if DEBUG
    case modelLab
    #endif

    var id: Self { self }
}
