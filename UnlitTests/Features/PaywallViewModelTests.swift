import Testing
import Foundation
@testable import Unlit

@MainActor
struct PaywallViewModelTests {
    final class Counter { var value = 0 }

    func make(_ subscriptions: FakeSubscriptionService, counter: Counter = Counter(), onNotNow: (@MainActor () -> Void)? = nil) -> PaywallViewModel {
        PaywallViewModel(subscriptions: subscriptions, onUnlocked: { counter.value += 1 }, onNotNow: onNotNow)
    }

    @Test func load_yearlyFirst_selected_trialLineWhenEligible() async {
        let vm = make(FakeSubscriptionService(status: .inactive, offers: [FakeSubscriptionService.monthly, FakeSubscriptionService.yearly]))
        #expect(vm.state == .loading)
        await vm.load()
        #expect(vm.state == .ready)
        #expect(vm.offers.map(\.id) == [SubscriptionProducts.yearly, SubscriptionProducts.monthly])
        #expect(vm.selectedID == SubscriptionProducts.yearly)
        #expect(vm.selectedHasFreeTrial)
    }

    @Test func notEligible_noTrialLine() async {
        let used = SubscriptionOffer(id: SubscriptionProducts.yearly, period: .year, displayPrice: "€19.99", hasFreeTrial: false)
        let vm = make(FakeSubscriptionService(status: .inactive, offers: [used]))
        await vm.load()
        #expect(!vm.selectedHasFreeTrial)
    }

    @Test func purchaseSuccess_callsOnUnlockedOnce() async {
        let counter = Counter()
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let vm = make(subscriptions, counter: counter)
        await vm.load()
        vm.selectedID = SubscriptionProducts.monthly
        await vm.purchase()
        #expect(subscriptions.purchases == [SubscriptionProducts.monthly])
        #expect(counter.value == 1)
        subscriptions.setStatus(.inactive)
        subscriptions.setStatus(.active)
        #expect(counter.value == 1)
    }

    @Test func purchaseCancelled_staysReady_noError() async {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        subscriptions.purchaseOutcome = .cancelled
        let vm = make(subscriptions)
        await vm.load()
        await vm.purchase()
        #expect(vm.state == .ready)
        #expect(!vm.purchaseFailed)
    }

    @Test func purchaseFailed_showsError() async {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        subscriptions.purchaseOutcome = .failed
        let vm = make(subscriptions)
        await vm.load()
        await vm.purchase()
        #expect(vm.state == .ready)
        #expect(vm.purchaseFailed)
    }

    @Test func purchasePending_showsPending_thenApprovalUnlocks() async {
        let counter = Counter()
        let subscriptions = FakeSubscriptionService(status: .inactive)
        subscriptions.purchaseOutcome = .pending
        let vm = make(subscriptions, counter: counter)
        await vm.load()
        await vm.purchase()
        #expect(vm.state == .pending)
        #expect(counter.value == 0)
        subscriptions.setStatus(.active)
        #expect(counter.value == 1)
    }

    @Test func noOffers_unavailable_retryLoadsAgain() async {
        let subscriptions = FakeSubscriptionService(status: .inactive, offers: [])
        let vm = make(subscriptions)
        await vm.load()
        #expect(vm.state == .unavailable)
        subscriptions.scriptedOffers = [FakeSubscriptionService.yearly]
        await vm.load()
        #expect(vm.state == .ready)
        #expect(subscriptions.offersCalls == 2)
    }

    @Test func restoreActive_unlocks_restoreNothing_saysSo() async {
        let counter = Counter()
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let vm = make(subscriptions, counter: counter)
        await vm.restore()
        #expect(vm.restoreFoundNothing)
        #expect(counter.value == 0)
        subscriptions.statusAfterRestore = .active
        await vm.restore()
        #expect(counter.value == 1)
        #expect(!vm.restoreFoundNothing)
    }

    /// Yearly first (selected), then monthly, then the one-time lifetime purchase.
    @Test func lifetime_listedLast_withoutTrial() async {
        let vm = make(FakeSubscriptionService(
            status: .inactive,
            offers: [FakeSubscriptionService.lifetime, FakeSubscriptionService.monthly, FakeSubscriptionService.yearly]))
        await vm.load()
        #expect(vm.offers.map(\.id) == [SubscriptionProducts.yearly, SubscriptionProducts.monthly, SubscriptionProducts.lifetime])
        #expect(vm.selectedID == SubscriptionProducts.yearly)
        vm.selectedID = SubscriptionProducts.lifetime
        #expect(!vm.selectedHasFreeTrial)
    }

    @Test func lifetimePurchase_unlocks() async {
        let counter = Counter()
        let subscriptions = FakeSubscriptionService(status: .inactive, offers: [FakeSubscriptionService.yearly, FakeSubscriptionService.lifetime])
        let vm = make(subscriptions, counter: counter)
        await vm.load()
        vm.selectedID = SubscriptionProducts.lifetime
        await vm.purchase()
        #expect(subscriptions.purchases == [SubscriptionProducts.lifetime])
        #expect(counter.value == 1)
    }

    /// Lifetime counts as Pro like a subscription does.
    @Test func lifetime_isAProProduct() {
        #expect(SubscriptionProducts.all.contains(SubscriptionProducts.lifetime))
    }

    @Test func notNow_onlyWhereOffered() {
        let counter = Counter()
        let skippable = make(FakeSubscriptionService(status: .inactive), onNotNow: { counter.value += 1 })
        #expect(skippable.canSkip)
        skippable.notNow()
        #expect(counter.value == 1)
        #expect(!make(FakeSubscriptionService(status: .inactive)).canSkip)
    }
}
