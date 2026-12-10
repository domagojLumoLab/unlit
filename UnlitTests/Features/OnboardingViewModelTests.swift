import Testing
import Foundation
@testable import Unlit

/// Profile store whose `save` can be made to throw.
actor SaveFailingProfileStore: ProfileStore {
    struct SaveError: Error {}
    private var profile: QuitProfile?
    private var failing: Bool
    init(failing: Bool) { self.failing = failing }
    func setFailing(_ value: Bool) { failing = value }
    func load() -> QuitProfile? { profile }
    func save(_ profile: QuitProfile) throws {
        if failing { throw SaveError() }
        self.profile = profile
    }
}

@MainActor
struct OnboardingViewModelTests {
    static let day: TimeInterval = 86_400

    @MainActor struct Harness {
        let app: AppCoordinator
        let environment: AppEnvironment
        let center: FakeNotificationCenter
        let downloader: FakeModelDownloader
        var viewModel: OnboardingViewModel { app.onboardingViewModel }
    }

    func harness(
        authorized: Bool = true, profiles: (any ProfileStore)? = nil, downloader: FakeModelDownloader = FakeModelDownloader(),
        appleIntelligence: AppleIntelligenceStatus = .unsupported
    ) -> Harness {
        let center = FakeNotificationCenter(authorized: authorized)
        let environment = AppEnvironment.test(
            center: center, downloader: downloader, profiles: profiles, appleIntelligence: appleIntelligence)
        return Harness(app: AppCoordinator(environment: environment), environment: environment, center: center, downloader: downloader)
    }

    private func validReasons(_ vm: OnboardingViewModel) { vm.setReasons(["More energy", "My family"]) }

    @Test func welcome_canAlwaysContinue_toPhase() {
        let h = harness()
        #expect(h.viewModel.canContinue(from: .welcome))
        h.viewModel.next(from: .welcome)
        #expect(h.app.onboarding.path == [.phase])
    }

    @Test func invalidHabits_disableNext() {
        let vm = harness().viewModel
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        #expect(vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 0, perPack: 20, packPrice: 6, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 101, perPack: 20, packPrice: 6, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 100, perPack: 50, packPrice: 6, currency: "EUR")
        #expect(vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 10, perPack: 0, packPrice: 6, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 10, perPack: 51, packPrice: 6, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 0, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: -1, currency: "EUR")
        #expect(!vm.canContinue(from: .smokingHabits))
    }

    @Test func priceTextIsParsedWithTheLocale() {
        let vm = harness().viewModel
        vm.setPackPriceText("6.50")
        #expect(vm.packPrice == Decimal(string: "6.5"))
        vm.setPackPriceText("abc")
        #expect(!vm.canContinue(from: .smokingHabits))
    }

    @Test func currencyDefaultsToLocale() {
        let vm = harness().viewModel
        #expect(vm.currency == (Locale.current.currency?.identifier ?? "EUR"))
    }

    @Test func quitDate61DaysAhead_rejected() {
        let vm = harness().viewModel
        let before = vm.quitDate
        #expect(vm.setQuitDate(Date().addingTimeInterval(61 * Self.day)) == false)
        #expect(vm.quitDate == before)
        #expect(vm.setQuitDate(Date().addingTimeInterval(60 * Self.day)))
        #expect(vm.setQuitDate(Date()))
        #expect(vm.setQuitDate(Date().addingTimeInterval(-2 * Self.day)) == false)
    }

    @Test func alreadyQuit_limitedTo365DaysBack_andNotFuture() {
        let vm = harness().viewModel
        vm.choosePhase(.alreadyQuit(since: Date().addingTimeInterval(-366 * Self.day)))
        #expect(!vm.canContinue(from: .phase))
        vm.choosePhase(.alreadyQuit(since: Date().addingTimeInterval(-365 * Self.day)))
        #expect(vm.canContinue(from: .phase))
        vm.choosePhase(.alreadyQuit(since: Date().addingTimeInterval(2 * Self.day)))
        #expect(!vm.canContinue(from: .phase))
    }

    @Test func nothingChosen_cannotContinueFromPhase() {
        #expect(!harness().viewModel.canContinue(from: .phase))
    }

    @Test func reasons_oneToThree_threeToHundredTwentyChars() {
        let vm = harness().viewModel
        vm.setReasons([])
        #expect(!vm.canContinue(from: .reasons))
        vm.setReasons(["abc"])
        #expect(vm.canContinue(from: .reasons))
        vm.setReasons(["ab"])
        #expect(!vm.canContinue(from: .reasons))
        vm.setReasons([String(repeating: "x", count: 120)])
        #expect(vm.canContinue(from: .reasons))
        vm.setReasons([String(repeating: "x", count: 121)])
        #expect(!vm.canContinue(from: .reasons))
        vm.setReasons(["one", "two", "three", "four"])
        #expect(!vm.canContinue(from: .reasons))
        vm.setReasons(["one", "two", "three"])
        #expect(vm.canContinue(from: .reasons))
    }

    @Test func finish_savesProfile_withCorrectPhase() async throws {
        // Already quit.
        let h = harness()
        let vm = h.viewModel
        let since = Date().addingTimeInterval(-10 * Self.day)
        vm.choosePhase(.alreadyQuit(since: since))
        vm.setHabits(perDay: 15, perPack: 20, packPrice: 7, currency: "EUR")
        vm.setReasons(["More energy"])
        await vm.finish()
        let saved = try #require(try await h.environment.profiles.load())
        #expect(saved.phase == .quit)
        let sinceDay = Calendar.current.startOfDay(for: since)
        #expect(saved.streakStart == sinceDay)
        #expect(saved.savingsAccrualStart == sinceDay)
        #expect(saved.cigarettesPerDay == 15)
        #expect(saved.cigarettesPerPack == 20)
        #expect(saved.packPrice == 7)
        #expect(saved.currencyCode == "EUR")
        #expect(saved.reasons == ["More energy"])
        #expect(h.app.flow == .main)

        // Quitting on a date.
        let h2 = harness()
        let vm2 = h2.viewModel
        let date = Date().addingTimeInterval(5 * Self.day)
        vm2.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        #expect(vm2.setQuitDate(date))
        vm2.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "USD")
        vm2.setReasons(["My family", "Money"])
        await vm2.finish()
        let saved2 = try #require(try await h2.environment.profiles.load())
        #expect(saved2.phase == .preparing(quitDate: Calendar.current.startOfDay(for: date)))
        #expect(saved2.streakStart == nil)
        #expect(saved2.currencyCode == "USD")
        #expect(saved2.reasons == ["My family", "Money"])
    }

    @Test func finish_withIncompleteInput_savesNothing() async throws {
        let h = harness()
        await h.viewModel.finish()
        #expect(try await h.environment.profiles.load() == nil)
        #expect(h.viewModel.finishState == .failed)
        #expect(h.app.flow != .main)
    }

    @Test func downloadStartsAtNotificationsStep() {
        let h = harness()
        let vm = h.viewModel
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        vm.next(from: .phase)
        vm.next(from: .quitDate)
        vm.next(from: .smokingHabits)
        #expect(h.downloader.startCalls == 0)
        vm.next(from: .reasons)
        #expect(h.app.onboarding.path.last == .triggers)
        #expect(h.downloader.startCalls == 0)
        vm.next(from: .triggers)
        #expect(h.app.onboarding.path.last == .notifications)
        #expect(h.downloader.startCalls == 1)
    }

    private func walkToPaywall(_ vm: OnboardingViewModel) {
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        for step: OnboardingStep in [.phase, .quitDate, .smokingHabits, .reasons, .triggers] { vm.next(from: step) }
    }

    /// Pro is optional: "Not now" goes on, and without Pro the model is never downloaded.
    @Test func paywallStep_notNow_continuesWithoutDownload() async {
        let downloader = FakeModelDownloader()
        let environment = AppEnvironment.test(downloader: downloader, subscriptions: FakeSubscriptionService(status: .inactive))
        let app = AppCoordinator(environment: environment)
        let vm = app.onboardingViewModel
        walkToPaywall(vm)
        #expect(app.onboarding.path.last == .paywall)
        #expect(vm.canContinue(from: .paywall))
        #expect(vm.paywall.canSkip)
        vm.paywall.notNow()
        #expect(app.onboarding.path.last == .notifications)
        await vm.requestNotifications()
        vm.retryDownload()
        #expect(downloader.startCalls == 0)
    }

    @Test func paywallStep_purchase_continues_andStartsTheDownload() async {
        let downloader = FakeModelDownloader()
        let environment = AppEnvironment.test(downloader: downloader, subscriptions: FakeSubscriptionService(status: .inactive))
        let app = AppCoordinator(environment: environment)
        let vm = app.onboardingViewModel
        walkToPaywall(vm)
        await vm.paywall.load()
        await vm.paywall.purchase()
        #expect(app.onboarding.path.last == .notifications)
        #expect(downloader.startCalls == 1)
    }

    /// Where the AI coach cannot run, Pro would add nothing: no paywall at all.
    @Test func noPaywall_whenTheModelDoesNotFit() {
        let environment = AppEnvironment.test(subscriptions: FakeSubscriptionService(status: .inactive), deviceFitsModel: false)
        let app = AppCoordinator(environment: environment)
        walkToPaywall(app.onboardingViewModel)
        #expect(app.onboarding.path.last == .notifications)
    }

    @Test func triggers_optional_multiSelect_savedInProfile() async throws {
        let h = harness()
        let vm = h.viewModel
        #expect(vm.canContinue(from: .triggers))
        #expect(!OnboardingViewModel.offeredTriggers.contains(.other))
        vm.toggleTrigger(.driving)
        vm.toggleTrigger(.coffee)
        vm.toggleTrigger(.stress)
        vm.toggleTrigger(.stress)
        #expect(vm.triggers == [.coffee, .driving])
        vm.choosePhase(.alreadyQuit(since: Date().addingTimeInterval(-3 * Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        await vm.finish()
        let saved = try #require(try await h.environment.profiles.load())
        #expect(saved.triggers == [.coffee, .driving])
    }

    @Test func triggers_skipped_savesNone() async throws {
        let h = harness()
        let vm = h.viewModel
        vm.choosePhase(.alreadyQuit(since: Date().addingTimeInterval(-3 * Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        await vm.finish()
        #expect(try #require(try await h.environment.profiles.load()).triggers.isEmpty)
    }

    // MARK: Apple Intelligence

    /// Walks to the notifications step and asks for permission, the two places the download starts.
    private func walkToNotifications(_ h: Harness) async {
        let vm = h.viewModel
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        for step: OnboardingStep in [.phase, .quitDate, .smokingHabits, .reasons, .triggers] { vm.next(from: step) }
        await vm.requestNotifications()
        vm.retryDownload()
    }

    @Test func appleReady_flow_neverStartsDownload() async {
        let h = harness(appleIntelligence: .ready)
        await walkToNotifications(h)
        #expect(h.app.onboarding.path.last == .notifications)
        #expect(h.downloader.startCalls == 0)
        #expect(h.viewModel.appleIntelligence == .ready)
    }

    @Test func applePreparing_flow_neverStartsDownload() async {
        let h = harness(appleIntelligence: .preparing)
        await walkToNotifications(h)
        #expect(h.downloader.startCalls == 0)
    }

    @Test func appleTurnedOff_flow_startsDownload() async {
        let h = harness(appleIntelligence: .turnedOff)
        await walkToNotifications(h)
        #expect(h.downloader.startCalls >= 1)
    }

    @Test func appleReady_modelStep_canContinue() {
        let h = harness(appleIntelligence: .ready)
        #expect(h.viewModel.canContinue(from: .modelDownload))
    }

    @Test func requestNotifications_startsDownloadOnce() async {
        let h = harness()
        await h.viewModel.requestNotifications()
        await h.viewModel.requestNotifications()
        #expect(h.downloader.startCalls == 1)
    }

    @Test func canContinueWhileDownloading() async throws {
        for state in [ModelState.notDownloaded, .waitingForWiFi, .downloading(fraction: 0.3), .failed(.other)] {
            let h = harness(downloader: FakeModelDownloader(state))
            #expect(h.viewModel.downloadState == state)
            #expect(h.viewModel.canContinue(from: .modelDownload))
        }
        let h = harness(downloader: FakeModelDownloader(.downloading(fraction: 0.3)))
        let vm = h.viewModel
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        h.downloader.subject.send(.downloading(fraction: 0.6))
        #expect(vm.downloadState == .downloading(fraction: 0.6))
        vm.next(from: .modelDownload)
        for _ in 0..<100 where h.app.flow != .main { try await Task.sleep(for: .milliseconds(20)) }
        #expect(h.app.flow == .main)
        #expect(h.downloader.cancelCalls == 0)
    }

    @Test func notificationsDenied_doesNotBlock() async {
        let h = harness(authorized: false)
        let vm = h.viewModel
        await vm.requestNotifications()
        #expect(h.center.authorizationCalls == 1)
        #expect(vm.notificationsDenied)
        #expect(vm.canContinue(from: .notifications))
        await vm.allowNotifications()
        #expect(h.app.onboarding.path.isEmpty)
    }

    @Test func notificationsGranted_advances() async {
        let h = harness(authorized: true)
        await h.viewModel.allowNotifications()
        #expect(!h.viewModel.notificationsDenied)
        #expect(h.app.onboarding.path == [.modelDownload])
    }

    @Test func finish_saveFails_showsErrorAndRetrySucceeds() async throws {
        let store = SaveFailingProfileStore(failing: true)
        let h = harness(profiles: store)
        let vm = h.viewModel
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        await vm.finish()
        #expect(vm.finishState == .failed)
        #expect(h.app.flow != .main)
        await store.setFailing(false)
        await vm.finish()
        #expect(vm.finishState == .idle)
        #expect(h.app.flow == .main)
        #expect(try await store.load() != nil)
    }

    @Test func finish_survivesCancellationOfTheCaller() async {
        let h = harness()
        let vm = h.viewModel
        vm.choosePhase(.quitOn(Date().addingTimeInterval(Self.day)))
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        validReasons(vm)
        let caller = Task { await vm.finish() }
        caller.cancel()
        await caller.value
        #expect(h.app.flow == .main)
        // The scheduler's refresh honours cancellation: it ran to the end, so messages are scheduled.
        #expect(!h.center.items.isEmpty)
    }

    @Test func releasingTheViewModel_doesNotCancelTheDownload() {
        let downloader = FakeModelDownloader()
        weak var weakVM: OnboardingViewModel?
        do {
            let vm = OnboardingViewModel(
                coordinator: OnboardingCoordinator(), download: downloader,
                notifications: FakeNotificationCenter(), finishOnboarding: { _ in true }
            )
            weakVM = vm
            vm.setReasons(["More energy"])
            vm.next(from: .reasons)
            vm.next(from: .triggers)
        }
        #expect(weakVM == nil)
        #expect(downloader.startCalls == 1)
        #expect(downloader.cancelCalls == 0)
    }

    // MARK: Calendar-day dates (fixed clock, Europe/Zagreb)

    private static let zagreb: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zagreb")!
        return calendar
    }()

    private static func zagrebDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        zagreb.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private final class Clock { var date: Date; init(_ date: Date) { self.date = date } }

    private func timedVM(clock: Clock, saved: SavedBox = SavedBox()) -> OnboardingViewModel {
        let vm = OnboardingViewModel(
            coordinator: OnboardingCoordinator(), download: FakeModelDownloader(),
            notifications: FakeNotificationCenter(),
            finishOnboarding: { saved.profile = $0; return true },
            currencyCode: "EUR", now: { clock.date }, calendar: Self.zagreb
        )
        vm.setHabits(perDay: 10, perPack: 20, packPrice: 6, currency: "EUR")
        vm.setReasons(["More energy"])
        return vm
    }

    private final class SavedBox { var profile: QuitProfile? }

    @Test func quitDateToday_at2300_savedAsStartOfDay_andReachesQuitImmediately() async throws {
        let now = Self.zagrebDate(2026, 12, 3, 8, 0)
        let saved = SavedBox()
        let vm = timedVM(clock: Clock(now), saved: saved)
        vm.choosePhase(.quitOn(Self.zagrebDate(2026, 12, 3, 23, 0)))
        #expect(vm.canContinue(from: .phase))
        await vm.finish()
        let profile = try #require(saved.profile)
        #expect(profile.phase == .preparing(quitDate: Self.zagrebDate(2026, 12, 3)))
        let reached = ProgressCalculator.reachQuitDateIfNeeded(profile: profile, now: now)
        #expect(reached.phase == .quit)
        #expect(reached.streakStart == Self.zagrebDate(2026, 12, 3))
    }

    @Test func sinceToday_savesQuitWithStartOfDayStreak() async throws {
        let saved = SavedBox()
        let vm = timedVM(clock: Clock(Self.zagrebDate(2026, 12, 3, 15, 30)), saved: saved)
        vm.choosePhase(.alreadyQuit(since: Self.zagrebDate(2026, 12, 3, 15, 30)))
        await vm.finish()
        let profile = try #require(saved.profile)
        #expect(profile.phase == .quit)
        #expect(profile.streakStart == Self.zagrebDate(2026, 12, 3))
        // A later time today is a future instant but the same calendar day; a tomorrow is rejected.
        #expect(!vm.isValidSinceDate(Self.zagrebDate(2026, 12, 4, 0, 1)))
    }

    @Test func sixtyDaysAheadAllowed_61Rejected_acrossDST() {
        // 2026-03-29 is the Zagreb spring-forward day (23-hour day inside the span).
        let clock = Clock(Self.zagrebDate(2026, 3, 20, 12, 0))
        let vm = timedVM(clock: clock)
        let day60 = Self.zagreb.date(byAdding: .day, value: 60, to: Self.zagrebDate(2026, 3, 20))!
        let day61 = Self.zagreb.date(byAdding: .day, value: 61, to: Self.zagrebDate(2026, 3, 20))!
        #expect(vm.setQuitDate(day60))
        #expect(vm.setQuitDate(day61) == false)
        #expect(vm.isValidQuitDate(Self.zagrebDate(2026, 5, 19, 23, 59)))
        #expect(!vm.isValidQuitDate(Self.zagrebDate(2026, 5, 20, 0, 0)))
        // 365 back across the same DST change.
        let back = Clock(Self.zagrebDate(2027, 3, 28, 12, 0))
        let vm2 = timedVM(clock: back)
        #expect(vm2.isValidSinceDate(Self.zagrebDate(2026, 3, 28)))
        #expect(!vm2.isValidSinceDate(Self.zagrebDate(2026, 3, 27)))
    }

    @Test func startedBeforeMidnight_finishedAfter_stillValidates() async throws {
        let clock = Clock(Self.zagrebDate(2026, 12, 3, 23, 50))
        let saved = SavedBox()
        let vm = timedVM(clock: clock, saved: saved)
        vm.choosePhase(.quitOn(Self.zagrebDate(2026, 12, 3, 23, 50)))
        #expect(vm.canContinue(from: .phase))
        clock.date = Self.zagrebDate(2026, 12, 4, 0, 10)
        await vm.finish()
        // "Today" picked before midnight becomes the new today.
        let profile = try #require(saved.profile)
        #expect(profile.phase == .preparing(quitDate: Self.zagrebDate(2026, 12, 4)))

        // Since-today picked before midnight is yesterday afterwards: still valid, start of that day.
        let saved2 = SavedBox()
        let clock2 = Clock(Self.zagrebDate(2026, 12, 3, 23, 50))
        let vm2 = timedVM(clock: clock2, saved: saved2)
        vm2.choosePhase(.alreadyQuit(since: clock2.date))
        clock2.date = Self.zagrebDate(2026, 12, 4, 0, 10)
        await vm2.finish()
        #expect(saved2.profile?.streakStart == Self.zagrebDate(2026, 12, 3))
        #expect(saved2.profile?.phase == .quit)
    }
}
