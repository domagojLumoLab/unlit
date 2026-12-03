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
    static let maxDaysAhead = 60
    static let maxDaysBack = 365
    static let reasonCountRange = 1...3
    static let reasonLengthRange = 3...120

    // MARK: State

    private(set) var choice: PhaseChoice?
    /// Date shown by the "when did you quit" picker; always valid.
    private(set) var sinceDate: Date
    /// Date shown by the quit date picker; always valid.
    private(set) var quitDate: Date
    private(set) var cigarettesPerDay = 20
    private(set) var cigarettesPerPack = 20
    private(set) var packPrice: Decimal = 0
    private(set) var currency: String
    private(set) var reasons: [String] = []
    /// What the person typed into the price field (the field itself parses nothing).
    private(set) var packPriceText = ""
    private(set) var notificationsDenied = false
    private(set) var downloadState: ModelState
    private(set) var finishState: FinishState = .idle

    let availableCurrencies: [String]

    // MARK: Dependencies

    @ObservationIgnored private let coordinator: OnboardingCoordinator
    @ObservationIgnored private let download: any ModelDownloading
    @ObservationIgnored private let notifications: any NotificationCenterClient
    @ObservationIgnored private let finisher: Finisher
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var downloadStarted = false
    @ObservationIgnored private var finishTask: Task<Void, Never>?
    @ObservationIgnored private var downloadSubscription: AnyCancellable?

    init(
        coordinator: OnboardingCoordinator,
        download: any ModelDownloading,
        notifications: any NotificationCenterClient,
        finishOnboarding: @escaping Finisher,
        currencyCode: String = Locale.current.currency?.identifier ?? "EUR",
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.coordinator = coordinator
        self.download = download
        self.notifications = notifications
        self.finisher = finishOnboarding
        self.now = now
        self.calendar = calendar
        currency = currencyCode
        sinceDate = now()
        quitDate = calendar.date(byAdding: .day, value: 1, to: now()) ?? now()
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
        coordinator.onFinish = { [weak self] in self?.startFinish() }
    }

    // MARK: Phase and dates

    private var today: Date { calendar.startOfDay(for: now()) }

    func isValidQuitDate(_ date: Date) -> Bool {
        let day = calendar.startOfDay(for: date)
        guard let last = calendar.date(byAdding: .day, value: Self.maxDaysAhead, to: today) else { return false }
        return day >= today && day <= last
    }

    func isValidSinceDate(_ date: Date) -> Bool {
        let day = calendar.startOfDay(for: date)
        guard let first = calendar.date(byAdding: .day, value: -Self.maxDaysBack, to: today) else { return false }
        return day >= first && day <= today
    }

    var quitDateRange: ClosedRange<Date> {
        let last = calendar.date(byAdding: .day, value: Self.maxDaysAhead, to: today) ?? today
        return today...last
    }

    var sinceDateRange: ClosedRange<Date> {
        let first = calendar.date(byAdding: .day, value: -Self.maxDaysBack, to: today) ?? today
        return first...now()
    }

    /// An invalid date is stored as the choice but blocks the step (`canContinue`), never silently fixed.
    func choosePhase(_ newChoice: PhaseChoice) {
        choice = newChoice
        switch newChoice {
        case .alreadyQuit(let since): if isValidSinceDate(since) { sinceDate = since }
        case .quitOn(let date): if isValidQuitDate(date) { quitDate = date }
        }
    }

    /// Returns whether the date was accepted; a rejected date changes nothing.
    @discardableResult
    func setQuitDate(_ date: Date) -> Bool {
        guard isValidQuitDate(date) else { return false }
        quitDate = date
        if case .quitOn = choice { choice = .quitOn(date) }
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
        case .phase: phaseIsValid
        case .quitDate: isValidQuitDate(quitDate)
        case .smokingHabits: habitsAreValid
        case .reasons: reasonsAreValid
        // Neither a denied permission nor a slow download may block the flow.
        case .notifications, .modelDownload: true
        }
    }

    // MARK: Navigation

    func next(from step: OnboardingStep) {
        guard canContinue(from: step) else { return }
        // The model download starts in the background as soon as the notifications step opens.
        if step == .reasons { startDownloadIfNeeded() }
        coordinator.next(from: step, choice: choice)
    }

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
        guard !downloadStarted else { return }
        downloadStarted = true
        download.start()
    }

    /// `start()` is a no-op while downloading or when ready, so this is safe to call again.
    func retryDownload() { download.start() }

    // MARK: Finish

    var profileToSave: QuitProfile? {
        guard phaseIsValid, habitsAreValid, reasonsAreValid, let choice else { return nil }
        let phase: QuitPhase
        let streakStart: Date?
        switch choice {
        case .alreadyQuit(let since):
            phase = .quit
            streakStart = since
        case .quitOn(let date):
            phase = .preparing(quitDate: date)
            streakStart = nil
        }
        return QuitProfile(
            phase: phase, streakStart: streakStart, cigarettesPerDay: cigarettesPerDay,
            cigarettesPerPack: cigarettesPerPack, packPrice: packPrice, currencyCode: currency,
            reasons: reasons, savingsAccrualStart: streakStart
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
