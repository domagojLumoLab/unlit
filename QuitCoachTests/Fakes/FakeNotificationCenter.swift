import Foundation
import Synchronization
@testable import QuitCoach

/// Records scheduled notifications; `authorized` is what `requestAuthorization()` answers.
final class FakeNotificationCenter: NotificationCenterClient {
    struct Item: Equatable, Sendable {
        var id: String
        var title: String
        var body: String
        var at: DateComponents
    }

    private struct State {
        var items: [Item] = []
        var removeAllCalls = 0
        var authorizationCalls = 0
    }

    private let state = Mutex(State())
    let authorized: Bool

    init(authorized: Bool = true) { self.authorized = authorized }

    var items: [Item] { state.withLock { $0.items } }
    var removeAllCalls: Int { state.withLock { $0.removeAllCalls } }
    var authorizationCalls: Int { state.withLock { $0.authorizationCalls } }

    func requestAuthorization() async -> Bool {
        state.withLock { $0.authorizationCalls += 1 }
        return authorized
    }
    func pendingIDs() async -> [String] { state.withLock { $0.items.map(\.id) } }

    func add(id: String, title: String, body: String, at: DateComponents) async throws {
        state.withLock { state in
            state.items.removeAll { $0.id == id }
            state.items.append(Item(id: id, title: title, body: body, at: at))
        }
    }

    func removeAll(prefix: String) async {
        state.withLock { state in
            state.removeAllCalls += 1
            state.items.removeAll { $0.id.hasPrefix(prefix) }
        }
    }
}
