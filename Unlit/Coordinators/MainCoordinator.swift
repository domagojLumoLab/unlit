import Observation

/// Owns the main tab, one `NavigationStack` path per tab and the SOS full-screen cover.
@MainActor
@Observable
final class MainCoordinator {
    var tab: MainTab = .home
    var homePath: [MainRoute] = []
    var checkInPath: [MainRoute] = []
    var settingsPath: [MainRoute] = []
    /// Presented as a `fullScreenCover`.
    var sheet: MainRoute?

    /// The path of the tab that is on screen.
    var activePath: [MainRoute] {
        switch tab {
        case .home: homePath
        case .checkIn: checkInPath
        case .settings: settingsPath
        }
    }

    func show(_ route: MainRoute) {
        switch route {
        case .sos: sheet = .sos
        default:
            switch tab {
            case .home: homePath.append(route)
            case .checkIn: checkInPath.append(route)
            case .settings: settingsPath.append(route)
            }
        }
    }

    /// False while a slip is being logged on any tab: a celebration waits until it is closed.
    var canCelebrate: Bool {
        ![homePath, checkInPath, settingsPath].contains { $0.contains(.slip) }
    }

    func dismiss() { sheet = nil }
}
