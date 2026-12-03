import Observation

/// Owns the main tab, the `NavigationStack` path and the SOS full-screen cover.
@MainActor
@Observable
final class MainCoordinator {
    var tab: MainTab = .home
    var path: [MainRoute] = []
    /// Presented as a `fullScreenCover`.
    var sheet: MainRoute?

    func show(_ route: MainRoute) {
        switch route {
        case .sos: sheet = .sos
        default: path.append(route)
        }
    }

    func dismiss() { sheet = nil }
}
