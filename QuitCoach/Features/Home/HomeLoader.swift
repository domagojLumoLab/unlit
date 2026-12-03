import Observation
import os

/// Loads the profile for Home. A failure (or a missing profile) is a visible state with Retry,
/// never an endless spinner.
@MainActor
@Observable
final class HomeLoader {
    enum State {
        case loading, failed, ready(HomeViewModel)
    }

    private(set) var state: State = .loading
    @ObservationIgnored private let profiles: any ProfileStore
    @ObservationIgnored private let makeViewModel: (QuitProfile) -> HomeViewModel
    private nonisolated static let log = Logger(subsystem: "com.lumolab.quitcoach", category: "home")

    init(profiles: any ProfileStore, makeViewModel: @escaping (QuitProfile) -> HomeViewModel) {
        self.profiles = profiles
        self.makeViewModel = makeViewModel
    }

    var viewModel: HomeViewModel? {
        if case .ready(let vm) = state { vm } else { nil }
    }

    func load() async {
        if viewModel != nil { return }
        state = .loading
        do {
            guard let profile = try await profiles.load() else { state = .failed; return }
            let vm = makeViewModel(profile)
            state = .ready(vm)
            await vm.load()
        } catch {
            Self.log.error("Loading the profile failed: \(String(describing: error))")
            state = .failed
        }
    }
}
