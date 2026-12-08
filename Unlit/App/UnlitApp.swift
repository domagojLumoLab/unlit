import SwiftUI
import UIKit

@main
struct UnlitApp: App {
    @State private var coordinator: AppCoordinator

    init() {
        let environment = AppEnvironment.live()
        // BGTaskScheduler only accepts registration before the app finishes launching.
        environment.scheduler.registerBackgroundRefresh()
        _coordinator = State(initialValue: AppCoordinator(
            environment: environment,
            isInBackground: { UIApplication.shared.applicationState == .background }
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(coordinator: coordinator)
                .task {
                    #if DEBUG
                    await Self.seedDemoProfileIfAsked(coordinator.environment)
                    #endif
                    await coordinator.start()
                }
        }
    }

    #if DEBUG
    /// DEBUG screenshots: `-UnlitDemo` saves a profile 12 days smoke-free, `-UnlitDemoPreparing` one
    /// whose quit date is in 5 days, so Home can be reached without going through onboarding.
    private static func seedDemoProfileIfAsked(_ environment: AppEnvironment) async {
        let arguments = ProcessInfo.processInfo.arguments
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let profile: QuitProfile
        if arguments.contains("-UnlitDemo") {
            let start = calendar.date(byAdding: .hour, value: -12 * 24 - 5, to: .now) ?? today
            profile = QuitProfile(
                phase: .quit, streakStart: start, cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 7,
                currencyCode: "EUR", reasons: ["For my kids"], relapseMode: .restart, savingsAccrualStart: start)
        } else if arguments.contains("-UnlitDemoPreparing") {
            let quit = calendar.date(byAdding: .day, value: 5, to: today) ?? today
            profile = QuitProfile(
                phase: .preparing(quitDate: quit), cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 7,
                currencyCode: "EUR", reasons: ["For my kids"], relapseMode: .restart)
        } else {
            return
        }
        try? await environment.profiles.save(profile)
    }
    #endif
}
