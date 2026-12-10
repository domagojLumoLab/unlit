import Combine
import Foundation
import Observation
import os

/// State and actions of the Home screen. Views only read this and call it; navigation goes out
/// through `onRoute`, and every profile change is saved first and then announced through
/// `onProfileChange` (which makes the morning messages regenerate).
@MainActor
@Observable
final class HomeViewModel {
    struct TriggerCount: Equatable {
        let trigger: Trigger
        let count: Int
    }

    /// What the "today" card shows; it follows the time of day.
    enum DayCard: Equatable {
        /// Today's morning message (`todayMessage`).
        case message
        case tip(String)
        case checkIn
        case checkedIn(String)
    }

    static let cigarettesRange = 1...20
    static let topTriggerCount = 3

    // MARK: State

    private(set) var profile: QuitProfile
    private(set) var snapshot: ProgressSnapshot
    private(set) var todayMessage: MorningMessage?
    private(set) var nextFact: RecoveryFact?
    /// Share of the way to `nextFact`, for the progress bar.
    private(set) var milestoneProgress: Double?
    /// Whole calendar days until the quit date; nil once the quit phase has started.
    private(set) var daysUntilQuit: Int?
    /// The most frequent triggers in the smoke log, most frequent first (at most three).
    private(set) var topTriggers: [TriggerCount] = []
    /// The `eveningSlip` text shown after a logged slip.
    private(set) var slipMessage: String?
    /// Set when saving failed; the screen shows a short notice.
    private(set) var saveFailed = false
    /// A milestone reached and not celebrated yet. It stays until `dismissCelebration()`, so one that
    /// was never on screen (another cover was up) is never marked as celebrated.
    private(set) var celebration: MilestoneCelebration?
    /// The milestones list, kept current by the clock.
    private(set) var milestoneRows: [MilestoneRow] = []
    private(set) var dayCard: DayCard = .message

    /// The next milestone ahead, for the Home card; nil before the quit date and once all are reached.
    var nextMilestone: MilestoneRow? {
        guard !isPreparing else { return nil }
        return milestoneRows.first { if case .next = $0.state { true } else { false } }
    }

    /// Whole smoke-free weeks in a row, from the first full week on; nil while preparing.
    var weekStreak: WeekStreak? {
        guard !isPreparing else { return nil }
        return WeekStreak(hoursSmokeFree: snapshot.hoursSmokeFree)
    }

    /// Share of the way from the last medal (or the start) to the next one, for the ring on Home;
    /// nil while preparing and once every medal is earned.
    var medalProgress: Double? {
        guard let next = nextMilestone?.milestone else { return nil }
        let from = next.previous?.hours ?? 0
        let share = (snapshot.hoursSmokeFree - from) / (next.hours - from)
        return min(max(share, 0), 1)
    }

    var isPreparing: Bool {
        if case .preparing = profile.phase { return true }
        return false
    }

    // MARK: Dependencies

    @ObservationIgnored private let profiles: any ProfileStore
    @ObservationIgnored private let journal: any JournalStore
    let catalog: ContentCatalog
    let language: AppLanguage
    /// Must never start an AI generation. `useStored` is false when the stored message may be outdated.
    @ObservationIgnored private let loadTodayMessage: (_ now: Date, _ useStored: Bool) async -> MorningMessage?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let onRoute: (MainRoute) -> Void
    @ObservationIgnored private let onProfileChange: (QuitProfile) -> Void
    @ObservationIgnored private let milestones: MilestoneMemory
    @ObservationIgnored private var slips: [Slip] = []
    @ObservationIgnored private var checkInDates: [Date] = []
    @ObservationIgnored private var smokeLog: [SmokeLogEntry] = []
    @ObservationIgnored private let onOpenCheckIn: () -> Void
    /// The triggers the morning message's tip is chosen by (same rule as the scheduler's).
    private var tipTriggers: [Trigger] { Trigger.top(chosen: profile.triggers, smokeLog: smokeLog, slips: slips) }
    @ObservationIgnored private var clockSubscription: AnyCancellable?
    @ObservationIgnored private var profileSubscription: AnyCancellable?
    @ObservationIgnored private var savedSubscription: AnyCancellable?
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var currentDay: Date
    /// A slip already in the journal whose profile save failed; a retry completes it instead of adding another.
    @ObservationIgnored private var pendingSlip: Slip?
    /// True only after an attempt on `pendingSlip` failed: it then waits for a retry and may be discarded.
    @ObservationIgnored private var pendingAwaitingRetry = false
    /// True for the whole of a `logSlip` call; nothing may discard its slip meanwhile.
    @ObservationIgnored private var isLoggingSlip = false
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "home")

    init(
        profile: QuitProfile,
        profiles: any ProfileStore,
        journal: any JournalStore,
        catalog: ContentCatalog,
        language: AppLanguage,
        todayMessage: @escaping (_ now: Date, _ useStored: Bool) async -> MorningMessage?,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        onRoute: @escaping (MainRoute) -> Void,
        onProfileChange: @escaping (QuitProfile) -> Void,
        milestones: MilestoneMemory,
        onOpenCheckIn: @escaping () -> Void = {}
    ) {
        self.profile = profile
        self.profiles = profiles
        self.journal = journal
        self.catalog = catalog
        self.language = language
        self.loadTodayMessage = todayMessage
        self.now = now
        self.calendar = calendar
        self.onRoute = onRoute
        self.onProfileChange = onProfileChange
        self.milestones = milestones
        self.onOpenCheckIn = onOpenCheckIn
        currentDay = calendar.startOfDay(for: now())
        snapshot = ProgressCalculator.snapshot(profile: profile, slips: [], now: now(), calendar: calendar)
        recompute(at: now())
    }

    // MARK: Loading and the clock

    /// Reads the journal and today's message. A store error keeps the empty state and sets `saveFailed`.
    func load() async {
        do {
            slips = try await journal.slips()
            smokeLog = try await journal.smokeLog()
            updateTopTriggers(smokeLog)
            checkInDates = try await journal.checkIns().map(\.date)
        } catch {
            Self.log.error("Loading the journal failed: \(String(describing: error))")
            saveFailed = true
        }
        recompute(at: now())
        // The counter and SOS never wait for the message; the card fills in when it arrives.
        reloadMessage(useStored: true)
    }

    private func reloadMessage(useStored: Bool) {
        messageTask?.cancel()
        let moment = now()
        messageTask = Task { [weak self] in
            guard let self else { return }
            let message = await self.loadTodayMessage(moment, useStored)
            guard !Task.isCancelled else { return }
            self.todayMessage = message
        }
    }

    /// Waits for a message load. For tests.
    func waitForMessage() async { await messageTask?.value }

    /// Recomputes on every tick of `clock`; `now` is the tick's own date, never a cached one.
    func bind(clock: AnyPublisher<Date, Never>) {
        // Combine ↔ async: the clock is a long-lived stream (one tick per second), so a publisher
        // subscription keeps `snapshot` current. The recomputation is a pure function, so the sink
        // needs no async hop; only persisting a phase change is handed to a task. The cancellable
        // lives in this view model and the sink holds `self` weakly, so there is no retain cycle.
        clockSubscription = clock.sink { [weak self] date in
            // The timer publishes on the main run loop, and tests send on the main actor.
            MainActor.assumeIsolated { self?.tick(date) }
        }
    }

    /// Takes over profile changes made elsewhere (Settings: relapse mode, currency, quit date).
    func bind(profileChanges: AnyPublisher<QuitProfile, Never>) {
        // Combine ↔ async: profile changes are a long-lived stream with several producers (onboarding,
        // Settings, slips), so this view model subscribes once and copies each change into its own
        // `profile` instead of being handed new values by every caller. The copy is a plain
        // assignment, so the sink needs no async hop. It never announces the change again.
        profileSubscription = profileChanges.sink { [weak self] changed in
            MainActor.assumeIsolated { self?.receive(changed) }
        }
    }

    /// Days whose morning message was just saved (the refresh runs after Home loaded, and the AI text
    /// replaces the template later): today's reloads the card, so it never needs a restart.
    func bind(messagesSaved: AnyPublisher<Date, Never>) {
        savedSubscription = messagesSaved.sink { [weak self] day in
            MainActor.assumeIsolated {
                guard let self, day == self.currentDay else { return }
                self.reloadMessage(useStored: true)
            }
        }
    }

    private func receive(_ changed: QuitProfile) {
        guard changed != profile else { return }
        let journeyChanged = changed.phase != profile.phase || changed.streakStart != profile.streakStart
        profile = changed
        recompute(at: now())
        if journeyChanged {
            slipMessage = nil
            reloadMessage(useStored: false)
        }
    }

    func tick(_ date: Date) {
        let reached = ProgressCalculator.reachQuitDateIfNeeded(profile: profile, now: date)
        let phaseFlipped = reached != profile
        if phaseFlipped {
            profile = reached
            persistAndAnnounce(reached)
        }
        recompute(at: date)
        let day = calendar.startOfDay(for: date)
        if phaseFlipped {
            currentDay = day
            reloadMessage(useStored: false)
        } else if day != currentDay {
            currentDay = day
            reloadMessage(useStored: true)
        }
    }

    /// Waits for a save started by a tick (the quit date reached). For tests and shutdown.
    func waitForPendingSave() async { await pendingSave?.value }

    private func recompute(at date: Date) {
        snapshot = ProgressCalculator.snapshot(profile: profile, slips: slips, now: date, calendar: calendar)
        nextFact = catalog.nextFact(afterHours: snapshot.hoursSmokeFree)
        milestoneProgress = catalog.milestoneProgress(afterHours: snapshot.hoursSmokeFree)
        if case .preparing(let quitDate) = profile.phase {
            daysUntilQuit = max(0, QuitDateRules.dayOffset(of: quitDate, now: date, calendar: calendar))
        } else {
            daysUntilQuit = nil
        }
        let rows = MilestoneSchedule.rows(from: profile.phase == .quit ? profile.streakStart : nil, now: date)
        if rows != milestoneRows { milestoneRows = rows }
        updateCelebration(at: date)
        updateDayCard(at: date)
    }

    // MARK: Milestones

    private func updateCelebration(at date: Date) {
        guard profile.phase == .quit, let start = profile.streakStart else {
            celebration = nil
            return
        }
        // A pending celebration from an older start (a restart meanwhile) is dropped.
        if let pending = celebration, pending.start != start { celebration = nil }
        guard celebration == nil else { return }
        let reached = MilestoneSchedule.reached(from: start, now: date)
        guard let milestone = MilestoneSchedule.toCelebrate(reached: reached, last: milestones.lastCelebrated(for: start))
        else { return }
        celebration = MilestoneCelebration(
            milestone: milestone, start: start,
            fact: Self.celebrationFact(for: milestone, catalog: catalog)?.text(in: language),
            moneySaved: snapshot.moneySaved, cigarettesNotSmoked: snapshot.cigarettesNotSmoked,
            isRepeat: MilestoneSchedule.isRepeat(profile))
    }

    /// A fact new since the previous milestone, so "1 week" does not repeat the 72-hour one. Twelve hours
    /// of slack let "1 year" (8760 h) use the one-year fact (8766 h) without "24 hours" taking the 48-hour one.
    static func celebrationFact(for milestone: Milestone, catalog: ContentCatalog) -> RecoveryFact? {
        let slack = 12.0
        let previous = milestone.previous.map { Double($0.hours) + slack } ?? 0
        return catalog.fact(forHours: Double(milestone.hours) + slack, reachedAfter: previous)
    }

    /// The person closed the celebration: it is remembered for this start and does not come back.
    func dismissCelebration() {
        guard let shown = celebration else { return }
        milestones.markCelebrated(shown.milestone, for: shown.start)
        celebration = nil
    }

    private func persistAndAnnounce(_ profile: QuitProfile) {
        let previous = pendingSave
        pendingSave = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            if await self.save(profile) { self.onProfileChange(profile) }
        }
    }

    private func save(_ profile: QuitProfile) async -> Bool {
        do {
            try await profiles.save(profile)
            saveFailed = false
            return true
        } catch {
            Self.log.error("Saving the profile failed: \(String(describing: error))")
            saveFailed = true
            return false
        }
    }

    // MARK: Routes

    func openSOS() { onRoute(.sos) }
    func openSlip() { onRoute(.slip) }
    func openRecoveryTimeline() { onRoute(.recoveryTimeline) }
    func openMilestones() { onRoute(.milestones) }
    func openCheckIn() { onOpenCheckIn() }

    /// Rereads the check-ins (one may have been saved on the Check-in tab), for the evening card.
    func refreshCheckIns() async {
        if let entries = try? await journal.checkIns() { checkInDates = entries.map(\.date) }
        recompute(at: now())
    }

    /// Morning (until noon): the morning message. Afternoon: the day's tip, the same curated one the
    /// morning message is built around, as a reminder. From 18:00: a nudge to check in, and once done,
    /// a line that closes the day.
    private func updateDayCard(at date: Date) {
        let hour = calendar.component(.hour, from: date)
        let card: DayCard
        if hour < 12 {
            card = .message
        } else if hour < 18 {
            card = tipForToday(at: date).map(DayCard.tip) ?? .message
        } else if !checkInDates.contains(where: { calendar.isDate($0, inSameDayAs: date) }) {
            card = .checkIn
        } else if isPreparing {
            card = tipForToday(at: date).map(DayCard.tip) ?? .message
        } else {
            let slipped = slips.contains { calendar.isDate($0.date, inSameDayAs: date) }
            let kind: FallbackKind = slipped ? .eveningSlip : .eveningGood
            let count = catalog.fallbackCount(kind, language: language)
            card = count > 0 ? .checkedIn(catalog.fallback(kind, language: language, index: dayNumber(of: date) % count)) : .message
        }
        if card != dayCard { dayCard = card }
    }

    private func dayNumber(of date: Date) -> Int { calendar.ordinality(of: .day, in: .era, for: date) ?? 0 }

    private func tipForToday(at date: Date) -> String? {
        catalog.dailyTip(dayNumber: dayNumber(of: date), triggers: tipTriggers, beforeQuit: isPreparing, language: language)
    }

    // MARK: Slips and smoke log

    /// The latest moment a slip may be dated: now.
    var slipDateLimit: Date { now() }

    var quitDateRange: ClosedRange<Date> { QuitDateRules.range(now: now(), calendar: calendar) }

    /// Logs a slip (1 to 20 cigarettes, dated now or earlier). In restart mode the streak restarts at
    /// the slip; savings are never reset. Returns `false` and changes nothing for invalid input or a
    /// failed save.
    @discardableResult
    func logSlip(cigarettes: Int, trigger: Trigger?, date: Date? = nil) async -> Bool {
        let moment = now()
        let slipDate = date ?? moment
        guard Self.cigarettesRange.contains(cigarettes), slipDate <= moment, !isLoggingSlip else { return false }
        isLoggingSlip = true
        defer { isLoggingSlip = false }
        let slip: Slip
        if let pending = pendingSlip, pending.cigarettes == cigarettes, pending.trigger == trigger,
           date == nil || date == pending.date {
            // An identical retry after a failed profile save: the slip is already stored, so it is not added again.
            slip = pending
        } else {
            // Different input: the earlier, never completed slip is removed so exactly one slip is stored.
            guard await removePendingSlip() else { return false }
            slip = Slip(id: UUID(), date: slipDate, cigarettes: cigarettes, trigger: trigger)
            do {
                try await journal.add(slip)
            } catch {
                Self.log.error("Saving the slip failed: \(String(describing: error))")
                saveFailed = true
                return false
            }
            pendingSlip = slip
        }
        pendingAwaitingRetry = false
        if !slips.contains(where: { $0.id == slip.id }) { slips.append(slip) }
        let updated = ProgressCalculator.applySlip(slip, to: profile)
        if updated != profile {
            guard await save(updated) else {
                pendingAwaitingRetry = true
                recompute(at: now())
                return false
            }
            profile = updated
        }
        pendingSlip = nil
        slipMessage = catalog.fallback(.eveningSlip, language: language, index: slips.count)
        recompute(at: now())
        reloadMessage(useStored: false)
        // Always announced: even in continue mode the slip log changes what the messages say.
        onProfileChange(profile)
        return true
    }

    /// Logs a cigarette smoked while preparing, with its trigger.
    func logSmoke(trigger: Trigger) async {
        do {
            try await journal.add(SmokeLogEntry(id: UUID(), date: now(), trigger: trigger))
            smokeLog = try await journal.smokeLog()
            updateTopTriggers(smokeLog)
        } catch {
            Self.log.error("Saving the smoke log failed: \(String(describing: error))")
            saveFailed = true
        }
    }

    /// Banks the savings and starts preparing for `date` (stored as the start of that day, today to 60
    /// days ahead). Returns `false` and changes nothing for an invalid date or a failed save.
    @discardableResult
    func setNewQuitDate(_ date: Date) async -> Bool {
        let moment = now()
        guard let updated = QuitDateRules.profile(
            settingQuitDate: date, profile: profile, slips: slips, now: moment, calendar: calendar
        ) else { return false }
        guard await save(updated) else { return false }
        profile = updated
        slipMessage = nil
        recompute(at: moment)
        reloadMessage(useStored: false)
        onProfileChange(updated)
        return true
    }

    /// Removes a slip that was stored but never completed (the sheet was closed without a retry).
    /// Returns `false` and keeps it when removing failed.
    /// A no-op while a `logSlip` is in flight and for a slip that is not waiting for a retry.
    @discardableResult
    func discardPendingSlip() async -> Bool {
        guard !isLoggingSlip, pendingAwaitingRetry else { return true }
        return await removePendingSlip()
    }

    private func removePendingSlip() async -> Bool {
        guard let pending = pendingSlip else { return true }
        do {
            try await journal.remove(slipID: pending.id)
        } catch {
            Self.log.error("Removing the pending slip failed: \(String(describing: error))")
            saveFailed = true
            return false
        }
        slips.removeAll { $0.id == pending.id }
        pendingSlip = nil
        pendingAwaitingRetry = false
        recompute(at: now())
        return true
    }

    func dismissSlipMessage() { slipMessage = nil }

    private func updateTopTriggers(_ log: [SmokeLogEntry]) {
        let counts = Dictionary(grouping: log, by: \.trigger).mapValues(\.count)
        topTriggers = counts
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            .prefix(Self.topTriggerCount)
            .map { TriggerCount(trigger: $0.key, count: $0.value) }
    }
}
