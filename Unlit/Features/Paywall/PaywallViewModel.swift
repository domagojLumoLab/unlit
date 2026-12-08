import Combine
import Foundation
import Observation

/// The paywall, used as an onboarding step and as the locked screen. Prices and the free week come
/// from the store; crisis and emergency help never depend on it.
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
    /// Yearly first.
    private(set) var offers: [SubscriptionOffer] = []
    var selectedID: String?
    private(set) var purchaseFailed = false
    private(set) var restoreFoundNothing = false
    /// A trial or subscription is active (e.g. the person came back to this step after buying): the
    /// screen offers Continue instead of another purchase.
    private(set) var isUnlocked = false
    let showsAICoach: Bool
    let crisisLine: CrisisLine
    let emergencyLine: EmergencyLine

    @ObservationIgnored private let subscriptions: any Subscribing
    @ObservationIgnored private let onUnlocked: @MainActor () -> Void
    @ObservationIgnored private var unlockedNotified = false
    @ObservationIgnored private var statusWatch: AnyCancellable?

    init(
        subscriptions: any Subscribing, catalog: ContentCatalog, language: AppLanguage, regionCode: String?,
        showsAICoach: Bool, onUnlocked: @escaping @MainActor () -> Void
    ) {
        self.subscriptions = subscriptions
        self.showsAICoach = showsAICoach
        self.onUnlocked = onUnlocked
        crisisLine = catalog.crisisLine(regionCode: regionCode, language: language)
        emergencyLine = catalog.emergencyLine(regionCode: regionCode, language: language)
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

    var crisisCallURL: URL? { SOSViewModel.callURL(for: crisisLine) }
    var emergencyCallURL: URL? { SOSViewModel.callURL(phone: emergencyLine.phone) }
    var helplineURL: URL { crisisLine.url }

    var features: [Feature] {
        var list = [
            Feature(symbol: "chart.line.uptrend.xyaxis", text: String(localized: "Your smoke-free days, savings and recovery timeline")),
            Feature(symbol: "sun.max", text: String(localized: "Morning messages with tips for your own triggers")),
            Feature(symbol: "wind", text: String(localized: "SOS help and a breathing exercise for cravings")),
            Feature(symbol: "moon.stars", text: String(localized: "A short evening check-in")),
        ]
        if showsAICoach {
            list.insert(Feature(symbol: "lock.shield", text: String(localized: "A private AI coach that runs only on your iPhone")), at: 0)
        }
        return list
    }

    func load() async {
        state = .loading
        let loaded = await subscriptions.offers()
        offers = loaded.sorted { $0.period == .year && $1.period != .year }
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
