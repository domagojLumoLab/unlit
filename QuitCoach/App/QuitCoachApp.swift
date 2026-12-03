import SwiftUI
import UIKit

@main
struct QuitCoachApp: App {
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
                .task { await coordinator.start() }
        }
    }
}
