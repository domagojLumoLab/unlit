import Combine
import Foundation
@testable import Unlit

/// Scripted `Subscribing`: settable status, offers and purchase outcome; counts calls.
@MainActor
final class FakeSubscriptionService: Subscribing {
    private let subject: CurrentValueSubject<SubscriptionStatus, Never>
    var scriptedOffers: [SubscriptionOffer]
    var purchaseOutcome: PurchaseOutcome = .purchased
    /// What `restore()` sets the status to; nil leaves it.
    var statusAfterRestore: SubscriptionStatus?
    private(set) var refreshCalls = 0
    private(set) var offersCalls = 0
    private(set) var purchases: [String] = []
    private(set) var restoreCalls = 0

    static let yearly = SubscriptionOffer(id: SubscriptionProducts.yearly, period: .year, displayPrice: "€19.99", hasFreeTrial: true)
    static let monthly = SubscriptionOffer(id: SubscriptionProducts.monthly, period: .month, displayPrice: "€2.99", hasFreeTrial: true)
    static let lifetime = SubscriptionOffer(id: SubscriptionProducts.lifetime, period: .lifetime, displayPrice: "€39.99", hasFreeTrial: false)

    init(status: SubscriptionStatus = .active, offers: [SubscriptionOffer] = [yearly, monthly]) {
        subject = CurrentValueSubject(status)
        scriptedOffers = offers
    }

    var status: AnyPublisher<SubscriptionStatus, Never> { subject.removeDuplicates().eraseToAnyPublisher() }
    var currentStatus: SubscriptionStatus { subject.value }
    func setStatus(_ status: SubscriptionStatus) { subject.send(status) }

    func refresh() async { refreshCalls += 1 }
    func offers() async -> [SubscriptionOffer] {
        offersCalls += 1
        return scriptedOffers
    }
    func purchase(_ offerID: String) async -> PurchaseOutcome {
        purchases.append(offerID)
        if purchaseOutcome == .purchased { subject.send(.active) }
        return purchaseOutcome
    }
    func restore() async {
        restoreCalls += 1
        if let statusAfterRestore { subject.send(statusAfterRestore) }
    }
}
