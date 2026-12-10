import Combine
import Foundation

/// Whether Unlit Pro is on: an active trial or subscription (billing grace period included), or the
/// lifetime purchase. `unknown` only until the first `refresh()`; it is never treated as locked.
enum SubscriptionStatus: Equatable, Sendable {
    case unknown, active, inactive
}

/// One way to get Pro, as the paywall shows it: a subscription or the one-time lifetime purchase.
/// Prices always come from the store.
struct SubscriptionOffer: Equatable, Sendable, Identifiable {
    enum Period: Sendable {
        case month, year
        /// Paid once, never renews (a non-consumable in-app purchase).
        case lifetime

        /// Order on the paywall: yearly first, lifetime last.
        var rank: Int {
            switch self {
            case .year: 0
            case .month: 1
            case .lifetime: 2
            }
        }
    }
    let id: String
    let period: Period
    let displayPrice: String
    /// The person can still get the free introductory week (Apple tracks this per Apple ID).
    let hasFreeTrial: Bool
}

enum PurchaseOutcome: Equatable, Sendable {
    case purchased, cancelled
    /// Waiting for approval, e.g. Ask to Buy; the status changes later through the store's updates.
    case pending
    case failed
}

enum SubscriptionProducts {
    static let monthly = "com.lumolab.unlit.pro.monthly"
    static let yearly = "com.lumolab.unlit.pro.yearly"
    /// One-time purchase (non-consumable): Pro for good.
    static let lifetime = "com.lumolab.unlit.pro.lifetime"
    static let all = [yearly, monthly, lifetime]
}

/// The subscription, behind a protocol so the app's locking logic is tested without StoreKit.
@MainActor
protocol Subscribing: AnyObject, Sendable {
    /// Long-lived; replays the current status on subscription.
    var status: AnyPublisher<SubscriptionStatus, Never> { get }
    var currentStatus: SubscriptionStatus { get }
    /// Re-reads the entitlements on the device (works offline).
    func refresh() async
    /// Yearly, monthly, lifetime; empty when the store cannot be reached.
    func offers() async -> [SubscriptionOffer]
    func purchase(_ offerID: String) async -> PurchaseOutcome
    /// Syncs purchases with the App Store, then refreshes.
    func restore() async
}

/// Always active: for SwiftUI previews and as the environment's default.
@MainActor
final class UnlockedSubscriptions: Subscribing {
    var status: AnyPublisher<SubscriptionStatus, Never> { Just(.active).eraseToAnyPublisher() }
    var currentStatus: SubscriptionStatus { .active }
    func refresh() async {}
    func offers() async -> [SubscriptionOffer] { [] }
    func purchase(_ offerID: String) async -> PurchaseOutcome { .purchased }
    func restore() async {}
}
