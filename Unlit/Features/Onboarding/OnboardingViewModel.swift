import Combine
import Foundation
import Observation

/// State, validation and the final hand-off of the onboarding flow. Views only read this and call it.
@MainActor
@Observable
final class OnboardingViewModel {
    /// Saves the profile and moves the app to the main flow; `false` when saving failed.
    typealias Finisher = @MainActor (QuitProfile) async -> Bool

    enum FinishState: Equatable { case idle, saving, failed }

    // MARK: Limits (single source for validation and the view hints)

    static let cigarettesPerDayRange = 1...100
    static let cigarettesPerPackRange = 1...50
    static let maxDaysAhead = QuitDateRules.maxDaysAhead
    static let maxDaysBack = 365
    static let reasonCountRange = 1...3
    static let reasonLengthRange = 3...120

    // MARK: State

    private(set) var choice: PhaseChoice?
    /// Day shown by the "when did you quit" picker: the chosen day, else today (read at the time).
    var sinceDate: Date { pickedSinceDate ?? today }
    /// Day shown by the quit date picker: the chosen day, else tomorrow (read at the time).
    var quitDate: Date { pickedQuitDate ?? (calendar.date(byAdding: .day, value: 1, to: today) ?? today) }
    private var pickedSinceDate: Date?
    private var pickedQuitDate: Date?
    private(set) var cigarettesPerDay = 20
    private(set) var cigarettesPerPack = 20
    private(set) var packPrice: Decimal = 0
    private(set) var currency: String
    private(set) var reasons: [String] = []
    /// Picked on the optional triggers step, in `Trigger.allCases` order.
    private(set) var triggers: [Trigger] = []
    /// What the person typed into the price field (the field itself parses nothing).
    private(set) var packPriceText = ""
    private(set) var notificationsDenied = false
    private(set) var downloadState: ModelState
    /// DEBUG only: downloaded / total, speed and time left, shown under the progress.
    private(set) var downloadDebugText: String?
    private(set) var finishState: FinishState = .idle

    let availableCurrencies: [String]
    /// Read once at launch. `.ready` and `.preparing`: Apple's model runs the coach (now or after the next
    /// launch), so the Gemma download is never started and the model step explains that instead.
    let appleIntelligence: AppleIntelligenceStatus

    // MARK: Dependencies

    @ObservationIgnored private let coordinator: OnboardingCoordinator
    @ObservationIgnored private let download: any ModelDownloading
    @ObservationIgnored private let notifications: any NotificationCenterClient
    @ObservationIgnored private let finisher: Finisher
    @ObservationIgnored private let subscriptions: any Subscribing
    @ObservationIgnored private let makePaywall: ((@escaping @MainActor () -> Void) -> PaywallViewModel)?
    /// The phone can run the AI coach, so Unlit Pro is offered (`AppEnvironment.deviceFitsModel`).
    @ObservationIgnored private let offersPro: Bool
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var downloadStarted = false
    @ObservationIgnored private var finishTask: Task<Void, Never>?
    @ObservationIgnored private var downloadSubscription: AnyCancellable?
    @ObservationIgnored private var bytesSubscription: AnyCancellable?
    @ObservationIgnored private var speedometer = DownloadSpeedometer()

    init(
        coordinator: OnboardingCoordinator,
        download: any ModelDownloading,
        notifications: any NotificationCenterClient,
        finishOnboarding: @escaping Finisher,
        subscriptions: any Subscribing = UnlockedSubscriptions(),
        makePaywall: ((@escaping @MainActor () -> Void) -> PaywallViewModel)? = nil,
        offersPro: Bool = true,
        appleIntelligence: AppleIntelligenceStatus = .unsupported,
        currencyCode: String = Locale.current.currency?.identifier ?? "EUR",
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.coordinator = coordinator
        self.download = download
        self.notifications = notifications
        self.finisher = finishOnboarding
        self.subscriptions = subscriptions
        self.makePaywall = makePaywall
        self.offersPro = offersPro
        self.appleIntelligence = appleIntelligence
        self.now = now
        self.calendar = calendar
        currency = currencyCode
        var codes = Locale.commonISOCurrencyCodes
        if !codes.contains(currencyCode) { codes.insert(currencyCode, at: 0) }
        availableCurrencies = codes
        downloadState = .notDownloaded

        // Combine ↔ async: the download state is a long-lived stream that outlives this screen and
        // replays its current value on subscription, so a publisher subscription (not a one-shot
        // await) keeps `downloadState` current. Cancelling the subscription on deinit never cancels
        // the download itself: that keeps running after onboarding.
        downloadSubscription = download.state.sink { [weak self] state in
            // `ModelDownloading` is main-actor isolated, so it publishes on the main thread.
            MainActor.assumeIsolated { self?.downloadState = state }
        }
        #if DEBUG
        // Combine ↔ async: byte counts arrive several times a second while the async download runs;
        // each one feeds the speedometer for the DEBUG readout.
        bytesSubscription = download.bytes.sink { [weak self] bytes in
            MainActor.assumeIsolated {
                guard let self, let bytes else { return }
                self.speedometer.record(bytes, at: Date())
                self.downloadDebugText = self.speedometer.debugText
            }
        }
        #endif
        coordinator.onFinish = { [weak self] in self?.startFinish() }
    }

    // MARK: Phase and dates

    /// "Today" is read whenever it is needed, never at creation, so crossing midnight mid-onboarding works.
    private var today: Date { calendar.startOfDay(for: now()) }

    /// Whole calendar days from today to the day of `date` (negative = past). Calendar-based, so a
    /// DST change inside the span does not shift the count.
    private func dayOffset(of date: Date) -> Int {
        calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? Int.max
    }

    /// Quit date: today up to 60 days ahead.
    func isValidQuitDate(_ date: Date) -> Bool { QuitDateRules.isValid(date, now: now(), calendar: calendar) }

    /// "Already quit since": today up to 365 days back, never a future day.
    func isValidSinceDate(_ date: Date) -> Bool { (-Self.maxDaysBack...0).contains(dayOffset(of: date)) }

    var quitDateRange: ClosedRange<Date> {
        QuitDateRules.range(now: now(), calendar: calendar)
    }

    var sinceDateRange: ClosedRange<Date> {
        (calendar.date(byAdding: .day, value: -Self.maxDaysBack, to: today) ?? today)...now()
    }

    /// Dates are stored as the start of the chosen local day (the picker keeps the time of day).
    /// An invalid date is stored as the choice but blocks the step (`canContinue`), never silently fixed.
    func choosePhase(_ newChoice: PhaseChoice) {
        switch newChoice {
        case .alreadyQuit(let since):
            let day = calendar.startOfDay(for: since)
            if isValidSinceDate(day) { pickedSinceDate = day }
            choice = .alreadyQuit(since: day)
        case .quitOn(let date):
            let day = calendar.startOfDay(for: date)
            if isValidQuitDate(day) { pickedQuitDate = day }
            choice = .quitOn(day)
        }
    }

    /// Returns whether the date was accepted; a rejected date changes nothing.
    @discardableResult
    func setQuitDate(_ date: Date) -> Bool {
        guard isValidQuitDate(date) else { return false }
        let day = calendar.startOfDay(for: date)
        pickedQuitDate = day
        if case .quitOn = choice { choice = .quitOn(day) }
        return true
    }

    // MARK: Habits and reasons

    func setHabits(perDay: Int, perPack: Int, packPrice: Decimal, currency: String) {
        cigarettesPerDay = perDay
        cigarettesPerPack = perPack
        self.packPrice = packPrice
        self.currency = currency
    }

    func setCigarettesPerDay(_ value: Int) {
        setHabits(perDay: value, perPack: cigarettesPerPack, packPrice: packPrice, currency: currency)
    }

    func setCigarettesPerPack(_ value: Int) {
        setHabits(perDay: cigarettesPerDay, perPack: value, packPrice: packPrice, currency: currency)
    }

    func setCurrency(_ code: String) {
        setHabits(perDay: cigarettesPerDay, perPack: cigarettesPerPack, packPrice: packPrice, currency: code)
    }

    /// Accepts "6,50" and "6.50"; anything else counts as no price.
    func setPackPriceText(_ text: String) {
        packPriceText = text
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let price = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")) ?? 0
        setHabits(perDay: cigarettesPerDay, perPack: cigarettesPerPack, packPrice: price, currency: currency)
    }

    func setReasons(_ newReasons: [String]) {
        reasons = newReasons.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// The three reason fields; empty ones are dropped.
    func setReasonText(_ text: String, at index: Int) {
        var drafts = reasonDrafts
        guard drafts.indices.contains(index) else { return }
        drafts[index] = text
        reasonDrafts = drafts
        setReasons(drafts.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }

    private(set) var reasonDrafts = ["", "", ""]

    /// The triggers offered on the triggers step (`other` says nothing a tip could use).
    static let offeredTriggers = Trigger.allCases.filter { $0 != .other }

    func toggleTrigger(_ trigger: Trigger) {
        var picked = Set(triggers)
        if picked.contains(trigger) { picked.remove(trigger) } else { picked.insert(trigger) }
        triggers = Trigger.allCases.filter(picked.contains)
    }

    var habitsAreValid: Bool {
        Self.cigarettesPerDayRange.contains(cigarettesPerDay)
            && Self.cigarettesPerPackRange.contains(cigarettesPerPack)
            && packPrice > 0
            && currency.count == 3
    }

    var reasonsAreValid: Bool {
        Self.reasonCountRange.contains(reasons.count)
            && reasons.allSatisfy { Self.reasonLengthRange.contains($0.count) }
    }

    var phaseIsValid: Bool {
        switch choice {
        case nil: false
        case .alreadyQuit(let since): isValidSinceDate(since)
        case .quitOn(let date): isValidQuitDate(date)
        }
    }

    func canContinue(from step: OnboardingStep) -> Bool {
        switch step {
        case .welcome: true
        case .phase: phaseIsValid
        case .quitDate: isValidQuitDate(quitDate)
        case .smokingHabits: habitsAreValid
        case .reasons: reasonsAreValid
        // Optional: no pick is fine.
        case .triggers: true
        // Pro is optional: "Not now" goes on as well.
        case .paywall: true
        // Neither a denied permission nor a slow download may block the flow.
        case .notifications, .modelDownload: true
        }
    }

    // MARK: Navigation

    func next(from step: OnboardingStep) {
        guard canContinue(from: step) else { return }
        let subscribed = subscriptions.currentStatus == .active
        // The model download starts in the background as soon as the notifications step opens, and
        // only with Pro (`startDownloadIfNeeded`).
        if step == .paywall || (step == .triggers && subscribed) { startDownloadIfNeeded() }
        coordinator.next(from: step, choice: choice, skipsPaywall: subscribed || !offersPro)
    }

    // MARK: Paywall

    /// The paywall step; a purchase (or an approval, or a restore) and "Not now" both move on to
    /// notifications.
    @ObservationIgnored private(set) lazy var paywall: PaywallViewModel = {
        let unlocked: @MainActor () -> Void = { [weak self] in self?.next(from: .paywall) }
        return makePaywall?(unlocked) ?? PaywallViewModel(
            subscriptions: subscriptions, onUnlocked: unlocked, onNotNow: unlocked)
    }()

    /// Unlit Pro is active, so the AI coach (and its download) is part of the setup.
    var hasPro: Bool { subscriptions.currentStatus != .inactive }

    // MARK: Notifications

    /// Asks for permission right here. A denial never blocks: the person continues and morning
    /// messages stay visible in the app.
    func requestNotifications() async {
        startDownloadIfNeeded()
        notificationsDenied = await notifications.requestAuthorization() == false
    }

    /// "Allow": advances on a yes; on a no it stays so the note about the app is shown.
    func allowNotifications() async {
        await requestNotifications()
        if !notificationsDenied { next(from: .notifications) }
    }

    // MARK: Download

    private func startDownloadIfNeeded() {
        guard hasPro, appleIntelligence.offersGemmaDownload, !downloadStarted else { return }
        downloadStarted = true
        download.start()
    }

    /// `start()` is a no-op while downloading or when ready, so this is safe to call again.
    func retryDownload() {
        guard hasPro, appleIntelligence.offersGemmaDownload else { return }
        download.start()
    }

    // MARK: Finish

    var profileToSave: QuitProfile? {
        guard habitsAreValid, reasonsAreValid, let choice else { return nil }
        let phase: QuitPhase
        let streakStart: Date?
        switch choice {
        case .alreadyQuit(let since):
            guard isValidSinceDate(since) else { return nil }
            let day = calendar.startOfDay(for: since)
            phase = .quit
            streakStart = day
        case .quitOn(let date):
            // A "today" picked before midnight and finished after it is now yesterday: it becomes
            // today. Anything beyond 60 days ahead is still refused.
            let offset = dayOffset(of: date)
            guard offset <= Self.maxDaysAhead else { return nil }
            phase = .preparing(quitDate: offset < 0 ? today : calendar.startOfDay(for: date))
            streakStart = nil
        }
        return QuitProfile(
            phase: phase, streakStart: streakStart, cigarettesPerDay: cigarettesPerDay,
            cigarettesPerPack: cigarettesPerPack, packPrice: packPrice, currencyCode: currency,
            reasons: reasons, savingsAccrualStart: streakStart, triggers: triggers
        )
    }

    /// Saves the profile from a task this view model owns. Not a `.task` modifier: once the save
    /// succeeds `flow` becomes `.main`, the onboarding view disappears and a view-bound task would be
    /// cancelled halfway through `finishOnboarding`, where the scheduler's refresh honours
    /// cancellation and would skip scheduling the first messages.
    func startFinish() {
        guard finishState != .saving else { return }
        guard let profile = profileToSave else {
            finishState = .failed
            return
        }
        finishState = .saving
        let finisher = finisher
        finishTask = Task { [weak self] in
            let saved = await finisher(profile)
            self?.finishState = saved ? .idle : .failed
            self?.finishTask = nil
        }
    }

    /// Starts (or joins) the save and waits for its outcome in `finishState`.
    func finish() async {
        startFinish()
        await finishTask?.value
    }
}
