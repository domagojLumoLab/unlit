# Unlit Pro (subscription) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 7-day free trial, then 2.99 €/month or 19.99 €/year (StoreKit 2). Without an active subscription the whole app is locked except crisis and emergency help.

**Architecture:** A `Subscribing` service (StoreKit 2 live, fakes in tests) publishes the subscription status as a long-lived Combine stream. `AppCoordinator` switches between `.main` and a new `.locked` flow and switches notifications, model warm-up and model download on or off. One `PaywallViewModel`/`PaywallView` serves both the onboarding step and the locked screen.

**Tech Stack:** Swift 6, SwiftUI, StoreKit 2, Combine (long-lived streams only), Swift Testing, XcodeGen.

**Spec:** `docs/specs/2026-12-08-subscription-design.md`

## Global Constraints

- Product ids: `com.lumolab.unlit.pro.monthly` (2.99 €/month) and `com.lumolab.unlit.pro.yearly` (19.99 €/year), one subscription group "Unlit Pro". Each has a 1-week free introductory offer.
- Prices and trial text always come from StoreKit (`Product.displayPrice`, intro offer eligibility). No amount is hard-coded in app code (only in the `.storekit` test file).
- Active means a verified, non-revoked, unexpired transaction for one of the two ids in `Transaction.currentEntitlements` (billing grace period included). Updates come from `Transaction.updates`.
- When locked: no morning or evening notifications are pending, the model is neither warmed up nor downloaded. The data is kept.
- The paywall always shows: both prices, the trial line when eligible, Restore, Terms (Apple standard EULA `https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`), Privacy Policy (`AppLinks.privacyPolicy`), and "Need help now?". That button opens the existing `CrisisCardView` and `EmergencyCardView`, with no subscription and no network needed.
- The feature list on the paywall names the AI coach only when `MemoryGatedCoachModel` would load the model on this device.
- Privacy stays "Data Not Collected": no SDK, no server.
- All new copy is in EN/DE/FR/ES/IT, uses informal address, and FR uses a no-break space before `: ? ! ;`.
- Combine only for long-lived streams, with each junction marked `// Combine ↔ async:`.

## Review Focus

1. The person is offline at launch with an active subscription. `currentEntitlements` works offline, so expect `.main`, not `.locked`.
2. The subscription expires while the app is open. Expect `.locked` at once, pending notifications removed, and nothing rescheduled by the next foreground refresh.
3. A purchase that is cancelled or pending ("Ask to Buy"). Expect the paywall to stay, show no error for a cancel, and a short note for pending.
4. A reinstall after the trial was used. Expect no trial line (not eligible) and the full price shown.
5. A person in crisis on the locked screen. Expect "Need help now?" to show the crisis line and emergency number with no StoreKit call.

---

### Task 1: Subscription service, StoreKit config, environment

**Files:**
- Create: `Unlit/Subscription/Subscription.swift`, `Unlit/Subscription/StoreKitSubscriptionService.swift`, `Unlit/Unlit.storekit`, `UnlitTests/Fakes/FakeSubscriptionService.swift`
- Modify: `Unlit/App/AppEnvironment.swift`, `project.yml` (run scheme `storeKitConfiguration: Unlit/Unlit.storekit`), `UnlitTests/Coordinators/CoordinatorTests.swift` (`AppEnvironment.test` gains `subscriptions:`)

**Interfaces (produced):**
```swift
enum SubscriptionStatus: Equatable, Sendable { case unknown, active, inactive }
struct SubscriptionOffer: Equatable, Sendable, Identifiable {
    enum Period: Sendable { case month, year }
    let id: String; let period: Period; let displayPrice: String; let hasFreeTrial: Bool
}
enum PurchaseOutcome: Equatable, Sendable { case purchased, cancelled, pending, failed }
@MainActor protocol Subscribing: AnyObject {
    var status: AnyPublisher<SubscriptionStatus, Never> { get }  // replays current
    var currentStatus: SubscriptionStatus { get }
    func refresh() async                   // re-reads currentEntitlements
    func offers() async -> [SubscriptionOffer]  // yearly first; [] when the store is unreachable
    func purchase(_ offerID: String) async -> PurchaseOutcome
    func restore() async                   // AppStore.sync(), then refresh
}
enum SubscriptionProducts { static let monthly, yearly: String; static let all: [String] }
```
- `AppEnvironment` gets `let subscriptions: any Subscribing` (init parameter, default `UnlockedSubscriptions()`, a tiny always-`.active` implementation for previews). `live()` passes `StoreKitSubscriptionService()`.

- [ ] Write `FakeSubscriptionService` (settable status, scripted offers and outcomes, call counters).
- [ ] Implement the live service: listens to `Transaction.updates` from init (finishing verified transactions), `refresh()` from `currentEntitlements`, `offers()` from `Product.products(for:)` with `subscription?.isEligibleForIntroOffer`.
- [ ] Add the `.storekit` file (group, two products, 1-week free intro offers) and the scheme reference. Regenerate with `xcodegen generate`.
- [ ] Build plus full test suite: `xcodebuild test -project Unlit.xcodeproj -scheme Unlit -destination 'id=72E4C915-62B5-4C0A-A9A8-A2A5F7A6AE2F'`. Expected: all pass.
- [ ] Commit.

### Task 2: Locking the app (coordinator, notifications, model)

**Files:**
- Modify: `Unlit/Coordinators/Routes.swift` (`AppFlow.locked`), `Unlit/Coordinators/AppCoordinator.swift`, `Unlit/Notifications/MorningMessageScheduler.swift`, `Unlit/Notifications/EveningReminder.swift`, `Unlit/App/AppEnvironment.swift`
- Test: `UnlitTests/Coordinators/CoordinatorTests.swift`, `UnlitTests/Notifications/MorningMessageSchedulerTests.swift`

**Interfaces:**
- `MorningMessageScheduler` and `EveningReminder` take `isEnabled: @MainActor () -> Bool` (default `{ true }`). When it returns false, `refresh`/`schedule` remove their pending requests and return. `AppEnvironment` wires both to `subscriptions.currentStatus != .inactive`.
- `AppCoordinator.start()` awaits `subscriptions.refresh()` before choosing the flow: a profile with `.inactive` gives `.locked`. A subscription on `status` (Combine ↔ async) moves `.main` to `.locked` when the status becomes `.inactive` (cancel warm-up, `coachService.suspend()`, remove morning and evening requests). It moves `.locked` to `.main` when the status becomes `.active` (`resume()`, warm-up, `modelDownload.resumeIfNeeded()`, scheduler refresh, evening schedule). Onboarding is not affected by these transitions.
- `resumeIfNeeded()` at launch and on foreground runs only when not `.inactive`.

- [ ] Failing tests:
  - `start_profileAndInactive_isLocked_noNotifications`
  - `start_profileAndActive_isMain`
  - `expiryWhileOpen_locks_andRemovesPendingNotifications`
  - `renewalWhileLocked_unlocks_andReschedules`
  - `lockedForegroundRefresh_schedulesNothing`
  - `noProfile_inactive_stillOnboarding`
  - scheduler: `disabled_refreshRemovesAndSchedulesNothing`
- [ ] Implement until they pass. Run the full suite.
- [ ] Commit.

### Task 3: Paywall (onboarding step and locked screen)

**Files:**
- Create: `Unlit/Features/Paywall/PaywallViewModel.swift`, `Unlit/Features/Paywall/PaywallView.swift`, `Unlit/Features/Paywall/UrgentHelpSheet.swift`, `Unlit/App/AppLinks.swift`
- Modify: `Routes.swift` (`OnboardingStep.paywall`, after `.triggers`), `OnboardingCoordinator.swift`, `OnboardingFlowView.swift`, `OnboardingViewModel.swift` (`canContinue(.paywall)` is true only when `.active`; the model download starts when leaving `.paywall`), `RootView.swift` (`.locked`), `AppCoordinator.swift` (`paywallViewModel`), `MemoryGatedCoachModel.swift` (`static func fits(availableBytes: Int) -> Bool`, used by `load()` and the paywall)
- Test: `UnlitTests/Features/PaywallViewModelTests.swift`, onboarding and coordinator tests

**Interfaces:**
```swift
@MainActor @Observable final class PaywallViewModel {
    enum State: Equatable { case loading, ready, unavailable, purchasing, pending }
    private(set) var state: State
    private(set) var offers: [SubscriptionOffer]   // yearly first
    var selectedID: String?                        // defaults to yearly
    let showsAICoach: Bool
    init(subscriptions: any Subscribing, catalog: ContentCatalog, language: AppLanguage,
         regionCode: String?, showsAICoach: Bool, onUnlocked: @escaping @MainActor () -> Void)
    func load() async; func purchase() async; func restore() async
    var crisisLine: CrisisLine; var emergencyLine: EmergencyLine  // for UrgentHelpSheet
}
enum AppLinks { static let terms: URL; static let privacyPolicy: URL }
```
- `onUnlocked` runs once when the status becomes `.active` (purchase or restore). Onboarding passes `next(from: .paywall)`. The locked screen needs no callback, because the coordinator observes the status.
- `.unavailable` (no offers, store unreachable) shows "Try again" and keeps Restore and help.

- [ ] Failing tests:
  - `load_yearlyFirst_selected_trialLineWhenEligible`
  - `purchaseSuccess_callsOnUnlockedOnce`
  - `purchaseCancelled_staysReady_noError`
  - `purchasePending_showsPending`
  - `noOffers_unavailable`
  - `restoreActive_unlocks`
  - `urgentHelp_availableWithoutStore` (crisis and emergency lines resolve with zero offers)
  - onboarding: `paywallStep_blocksUntilActive_downloadStartsAfter`
- [ ] Implement the view model, the view (in the style of `OnboardingPage`) and the help sheet.
- [ ] Run the full suite. Commit.

### Task 4: Settings, copy, docs

**Files:**
- Modify: `Unlit/Features/Settings/SettingsView.swift` and `SettingsViewModel.swift` (section "Subscription": status line, "Manage subscription" via `.manageSubscriptionsSheet`, "Restore purchases"), `Unlit/Resources/Localizable.xcstrings` (all new strings in 4 translations), `docs/open-items.md` (owner: Paid Apps agreement, products, privacy policy URL into `AppLinks.privacyPolicy`, App Store description with prices; native review of the paywall copy)
- Test: `SettingsViewModelTests` gets `restore_callsService`. `LocalizationTests` covers the new keys.

- [ ] Write the test, implement, add the translations, run the full suite. Expected: all pass, and `LocalizationTests` passes too.
- [ ] Commit.
