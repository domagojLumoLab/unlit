import Combine
import Foundation
import os
import StoreKit

/// `Subscribing` backed by StoreKit 2. No server: entitlements come from the device's StoreKit cache,
/// which also works offline, and changes (renewal, expiry, refund, a purchase on another device)
/// arrive through `Transaction.updates`.
@MainActor
final class StoreKitSubscriptionService: Subscribing {
    private let subject = CurrentValueSubject<SubscriptionStatus, Never>(.unknown)
    private var products: [String: Product] = [:]
    private var updates: Task<Void, Never>?
    /// Overlapping refreshes (launch, updates, purchase, restore): only the newest may publish.
    private var refreshGeneration = 0
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "subscription")

    var status: AnyPublisher<SubscriptionStatus, Never> { subject.removeDuplicates().eraseToAnyPublisher() }
    var currentStatus: SubscriptionStatus { subject.value }

    init() {
        // Started at once, as Apple asks, so no transaction finished elsewhere is missed.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        // A background launch (refresh task) may need the status before the coordinator asks.
        Task { [weak self] in await self?.refresh() }
    }

    deinit { updates?.cancel() }

    /// `currentEntitlements` already holds only what the person is entitled to now, billing grace
    /// period included (whose transaction has a past expiry date), so no expiry check of our own.
    /// A lifetime purchase stays in it for good (unless refunded, which sets `revocationDate`).
    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  SubscriptionProducts.all.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            active = true
        }
        guard generation == refreshGeneration else { return }
        subject.send(active ? .active : .inactive)
    }

    func offers() async -> [SubscriptionOffer] {
        do {
            let loaded = try await Product.products(for: SubscriptionProducts.all)
            products = Dictionary(loaded.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        } catch {
            Self.log.error("Loading products failed: \(String(describing: error))")
            return []
        }
        var result: [SubscriptionOffer] = []
        for id in SubscriptionProducts.all {
            guard let product = products[id] else { continue }
            guard let subscription = product.subscription else {
                // The lifetime purchase: no period, no trial.
                result.append(SubscriptionOffer(id: id, period: .lifetime, displayPrice: product.displayPrice, hasFreeTrial: false))
                continue
            }
            let eligible = await subscription.isEligibleForIntroOffer
            let freeIntro = subscription.introductoryOffer?.paymentMode == .freeTrial
            result.append(SubscriptionOffer(
                id: id,
                period: subscription.subscriptionPeriod.unit == .year ? .year : .month,
                displayPrice: product.displayPrice,
                hasFreeTrial: eligible && freeIntro
            ))
        }
        return result
    }

    func purchase(_ offerID: String) async -> PurchaseOutcome {
        guard let product = products[offerID] else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                await transaction.finish()
                await refresh()
                return currentStatus == .active ? .purchased : .failed
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            Self.log.error("Purchase failed: \(String(describing: error))")
            return .failed
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            Self.log.error("Restore failed: \(String(describing: error))")
        }
        await refresh()
    }
}
