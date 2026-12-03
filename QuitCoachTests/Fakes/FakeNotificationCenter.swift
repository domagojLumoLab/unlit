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
        var repeats = false
    }

    private struct State {
        var items: [Item] = []
        var removeAllCalls = 0
        var authorizationCalls = 0
        var permission: NotificationPermission?
        var authorized = true
    }

    private let state = Mutex(State())
    var authorized: Bool { state.withLock { $0.authorized } }

    /// `permission` is what `permission()` answers; it follows `authorized` unless given.
    init(authorized: Bool = true, permission: NotificationPermission? = nil) {
        state.withLock { $0.permission = permission; $0.authorized = authorized }
    }

    /// Simulates the person allowing (or denying) notifications in iOS Settings.
    func setAuthorized(_ value: Bool) { state.withLock { $0.authorized = value; $0.permission = nil } }

    func setPermission(_ permission: NotificationPermission) { state.withLock { $0.permission = permission } }

    var items: [Item] { state.withLock { $0.items } }
    var removeAllCalls: Int { state.withLock { $0.removeAllCalls } }
    var authorizationCalls: Int { state.withLock { $0.authorizationCalls } }

    func requestAuthorization() async -> Bool {
        state.withLock { $0.authorizationCalls += 1 }
        return authorized
    }
    func permission() async -> NotificationPermission {
        state.withLock { $0.permission } ?? (authorized ? .authorized : .denied)
    }

    func pendingIDs() async -> [String] { state.withLock { $0.items.map(\.id) } }

    func add(id: String, title: String, body: String, at: DateComponents) async throws {
        state.withLock { state in
            state.items.removeAll { $0.id == id }
            state.items.append(Item(id: id, title: title, body: body, at: at))
        }
    }

    func addDaily(id: String, title: String, body: String, at: DateComponents) async throws {
        state.withLock { state in
            state.items.removeAll { $0.id == id }
            state.items.append(Item(id: id, title: title, body: body, at: at, repeats: true))
        }
    }

    func removeAll(prefix: String) async {
        state.withLock { state in
            state.removeAllCalls += 1
            state.items.removeAll { $0.id.hasPrefix(prefix) }
        }
    }
}
