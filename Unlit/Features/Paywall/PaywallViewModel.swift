import Combine
import Foundation
import Observation

/// Unlit Pro, the AI coach: an onboarding step and a sheet from Settings. Everything else in the app
/// is free. Prices and the free week come from the store.
@MainActor
@Observable
final class PaywallViewModel {
    enum State: Equatable {
        case loading, ready
        /// The store could not be reached: Try again, Restore and help stay available.
        case unavailable
        case purchasing
        /// Waiting for approval (Ask to Buy); the app unlocks by itself once approved.
        case pending
    }

    struct Feature: Equatable, Identifiable {
        let symbol: String
        let text: String
        var id: String { symbol }
    }

    private(set) var state: State = .loading
    /// Yearly, monthly, then lifetime.
    private(set) var offers: [SubscriptionOffer] = []
    var selectedID: String?
    private(set) var purchaseFailed = false
    private(set) var restoreFoundNothing = false
    /// A trial or subscription is active (e.g. the person came back to this step after buying): the
    /// screen offers Continue instead of another purchase.
    private(set) var isUnlocked = false

    @ObservationIgnored private let subscriptions: any Subscribing
    @ObservationIgnored private let onUnlocked: @MainActor () -> Void
    @ObservationIgnored private let onNotNow: (@MainActor () -> Void)?
    @ObservationIgnored private var unlockedNotified = false
    @ObservationIgnored private var statusWatch: AnyCancellable?

    init(
        subscriptions: any Subscribing, onUnlocked: @escaping @MainActor () -> Void,
        onNotNow: (@MainActor () -> Void)? = nil
    ) {
        self.subscriptions = subscriptions
        self.onUnlocked = onUnlocked
        self.onNotNow = onNotNow
        // Combine ↔ async: the status is a long-lived stream; an approval that was pending (Ask to Buy)
        // or a purchase on another device can arrive at any time and must unlock without a tap.
        statusWatch = subscriptions.status.sink { [weak self] status in
            MainActor.assumeIsolated {
                self?.isUnlocked = status == .active
                if status == .active { self?.notifyUnlocked() }
            }
        }
    }

    var selectedOffer: SubscriptionOffer? { offers.first { $0.id == selectedID } }
    var selectedHasFreeTrial: Bool { selectedOffer?.hasFreeTrial ?? false }

    /// What Pro adds. The rest of the app is free and not listed here.
    var features: [Feature] {
        [
            Feature(symbol: "lock.shield", text: String(localized: "A private AI coach that runs only on your iPhone")),
            Feature(symbol: "bubble.left.and.text.bubble.right", text: String(localized: "Talk a craving through in SOS, in your own words")),
            Feature(symbol: "moon.stars", text: String(localized: "A personal reply to every evening check-in")),
            Feature(symbol: "sun.max", text: String(localized: "Morning messages written for your day and your triggers")),
        ]
    }

    /// The offer can be left for later (onboarding, the sheet in Settings).
    var canSkip: Bool { onNotNow != nil }

    func notNow() { onNotNow?() }

    func load() async {
        state = .loading
        let loaded = await subscriptions.offers()
        offers = loaded.sorted { $0.period.rank < $1.period.rank }
        if selectedID == nil || !offers.contains(where: { $0.id == selectedID }) {
            selectedID = offers.first?.id
        }
        state = offers.isEmpty ? .unavailable : .ready
    }

    func purchase() async {
        guard let id = selectedID, state == .ready || state == .pending else { return }
        purchaseFailed = false
        restoreFoundNothing = false
        state = .purchasing
        switch await subscriptions.purchase(id) {
        case .purchased: state = .ready
        case .cancelled: state = .ready
        case .pending: state = .pending
        case .failed:
            state = .ready
            purchaseFailed = true
        }
    }

    func restore() async {
        purchaseFailed = false
        await subscriptions.restore()
        restoreFoundNothing = subscriptions.currentStatus != .active
    }

    /// Continue from an already unlocked paywall (not latched, unlike the automatic callback).
    func continueUnlocked() {
        guard isUnlocked else { return }
        onUnlocked()
    }

    private func notifyUnlocked() {
        guard !unlockedNotified else { return }
        unlockedNotified = true
        onUnlocked()
    }
}

/// One sheet per offer (Settings shows it with `sheet(item:)`).
extension PaywallViewModel: Identifiable {}
