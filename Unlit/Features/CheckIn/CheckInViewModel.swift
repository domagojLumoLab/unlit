import Combine
import Foundation
import Observation
import os

/// State and actions of the evening check-in: a short text (at most 280 characters), saved as the
/// day's single entry, and a reply from the coach that is shown as it arrives.
///
/// - One entry per calendar day: a new submit on the same day replaces it.
/// - The person's text is saved before the reply starts, so closing the screen mid-reply keeps it;
///   only the reply is dropped.
/// - Every reply, AI or template, comes from `CoachService`. Chunks arrive already safety-checked;
///   a reply that is not `.ai` replaces everything shown. Raw tokens never reach this class.
/// - A crisis reply shows the crisis card and locks the check-in for the rest of that day.
@MainActor
@Observable
final class CheckInViewModel {
    static let maxLength = 280

    /// Characters in the input, updated once typing pauses (see `bindInput`).
    private(set) var characterCount = 0
    /// True once the input has settled on text the coach can answer.
    private(set) var coachReady = false
    private(set) var aiAvailable = false
    /// The phone could run the AI coach but Unlit Pro is not active: the short-tips note says where to get it.
    private(set) var proMissing = false
    private(set) var isStreaming = false
    /// The coach's reply: validated sentences while streaming, then the final text (the template when
    /// the reply was not AI), so no half-streamed text rejected by the safety filter stays around.
    private(set) var replyText = ""
    /// Today's saved entry, if any.
    private(set) var todayEntry: CheckIn?
    /// Mood tags picked for today, in catalog order. With at least one, the text may stay empty.
    private(set) var selectedMoods: [Mood] = []
    private(set) var crisisLine: CrisisLine?
    /// Set by an urgent-symptom reply: the emergency number card. Does not lock the AI.
    private(set) var emergencyLine: EmergencyLine?
    /// Set when saving failed; the screen shows a short notice.
    private(set) var saveFailed = false
    /// Set by the standing "Need urgent help?" link (M-3): shows the crisis card without locking the AI.
    private(set) var helpRequested = false
    /// The day a crisis reply locked the AI; the lock ends with that day.
    private var lockedDay: Date?

    var remaining: Int { Self.maxLength - characterCount }
    var isOverLimit: Bool { characterCount > Self.maxLength }

    /// True for the rest of the day on which a crisis reply was given.
    var isAILocked: Bool {
        guard let lockedDay else { return false }
        return lockedDay == calendar.startOfDay(for: now())
    }
    var isInputDisabled: Bool { isAILocked }

    /// The dialer link: only when the line has a number.
    var crisisCallURL: URL? { showsCrisisCard ? crisisLine.flatMap(SOSViewModel.callURL(for:)) : nil }
    /// The crisis card shows after a crisis reply (for that day) or when the person asked for help.
    var showsCrisisCard: Bool { crisisLine != nil && (isAILocked || helpRequested) }

    /// The standing help link: shows the crisis card for the person's region.
    func showHelp() {
        crisisLine = catalog.crisisLine(regionCode: regionCode, language: language)
        helpRequested = true
    }
    var emergencyCallURL: URL? { emergencyLine.flatMap { SOSViewModel.callURL(phone: $0.phone) } }
    /// The catalog's general fallback, shown with every crisis card.
    var helplineURL: URL { catalog.crisisLine(regionCode: nil, language: language).url }

    @ObservationIgnored private let coach: CoachService
    @ObservationIgnored private let profiles: any ProfileStore
    @ObservationIgnored private let journal: any JournalStore
    @ObservationIgnored private let catalog: ContentCatalog
    @ObservationIgnored private let regionCode: String?
    @ObservationIgnored private let language: AppLanguage
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let announcer: @MainActor (String) -> Void
    @ObservationIgnored private let debounceInput: (AnyPublisher<String, Never>) -> AnyPublisher<String, Never>
    @ObservationIgnored private var stateSubscription: AnyCancellable?
    @ObservationIgnored private var proSubscription: AnyCancellable?
    @ObservationIgnored private var inputSubscription: AnyCancellable?
    @ObservationIgnored private var runTask: Task<Bool, Never>?
    @ObservationIgnored private var warmupTask: Task<Void, Never>?
    @ObservationIgnored private var warmedHere = false
    @ObservationIgnored private let afterCoachWarmed: @MainActor () -> Void
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "checkin")

    /// `scheduler` runs the typing debounce; tests pass a scheduler they control.
    init<S: Scheduler>(
        coach: CoachService,
        profiles: any ProfileStore,
        journal: any JournalStore,
        catalog: ContentCatalog,
        regionCode: String?,
        language: AppLanguage = .en,
        aiAvailable: AnyPublisher<Bool, Never>,
        proMissing: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher(),
        scheduler: S,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        announcer: @escaping @MainActor (String) -> Void = { _ in },
        afterCoachWarmed: @escaping @MainActor () -> Void = {}
    ) {
        self.afterCoachWarmed = afterCoachWarmed
        self.coach = coach
        self.profiles = profiles
        self.journal = journal
        self.catalog = catalog
        self.regionCode = regionCode
        self.language = language
        self.now = now
        self.calendar = calendar
        self.announcer = announcer
        debounceInput = { $0.debounce(for: .seconds(0.3), scheduler: scheduler).eraseToAnyPublisher() }
        // Combine ↔ async: the coach's availability is a long-lived stream, so a subscription keeps
        // `aiAvailable` current for the whole session. The publisher emits on the main queue.
        stateSubscription = aiAvailable.sink { [weak self] available in
            MainActor.assumeIsolated {
                self?.aiAvailable = available
            }
        }
        proSubscription = proMissing.sink { [weak self] missing in
            MainActor.assumeIsolated { self?.proMissing = missing }
        }
    }

    convenience init(
        coach: CoachService,
        profiles: any ProfileStore,
        journal: any JournalStore,
        catalog: ContentCatalog,
        regionCode: String?,
        language: AppLanguage = .en,
        aiAvailable: AnyPublisher<Bool, Never>,
        proMissing: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher(),
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        announcer: @escaping @MainActor (String) -> Void = { _ in },
        afterCoachWarmed: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            coach: coach, profiles: profiles, journal: journal, catalog: catalog, regionCode: regionCode,
            language: language, aiAvailable: aiAvailable, proMissing: proMissing, scheduler: DispatchQueue.main, now: now, calendar: calendar,
            announcer: announcer, afterCoachWarmed: afterCoachWarmed)
    }

    isolated deinit {
        runTask?.cancel()
        warmupTask?.cancel()
    }

    // MARK: Typing

    func bindInput(_ text: AnyPublisher<String, Never>) {
        // Combine ↔ async: keystrokes are a stream over time, so `.debounce(for: 0.3 s)` waits for a
        // pause in typing; only then are the counter and the "ready" state updated (and the model
        // warmed up). The reply itself is an async call, started by the explicit send button.
        inputSubscription = debounceInput(text).sink { [weak self] text in
            MainActor.assumeIsolated { self?.inputSettled(text) }
        }
    }

    private func inputSettled(_ text: String) {
        characterCount = text.count
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        coachReady = hasText && !isOverLimit && !isInputDisabled
        if coachReady, aiAvailable {
            // Loads the model while the person is still typing, so the reply starts sooner.
            startWarmUp()
        }
    }

    /// The check-in opened (after `load()`): with no entry yet today, the model loads while the person
    /// picks a mood and writes.
    func screenOpened() {
        guard aiAvailable, !isInputDisabled, todayEntry == nil else { return }
        startWarmUp()
    }

    /// Starts loading the model, the only place besides typing that does (loading it at launch
    /// stuttered the app). Leaving the screen then reports it once (`afterCoachWarmed`).
    private func startWarmUp() {
        guard warmupTask == nil else { return }
        warmedHere = true
        warmupTask = Task { [coach] in await coach.prepare() }
    }

    private func reportWarmUp() {
        guard warmedHere else { return }
        warmedHere = false
        afterCoachWarmed()
    }

    // MARK: Loading

    /// Shows today's saved entry (and its reply), if there is one.
    func load() async {
        do {
            let entries = try await journal.checkIns()
            todayEntry = entries.last { calendar.isDate($0.date, inSameDayAs: now()) }
            if selectedMoods.isEmpty { selectedMoods = todayEntry?.moods ?? [] }
            if !isStreaming { replyText = todayEntry?.reply ?? "" }
        } catch {
            Self.log.error("Loading the check-ins failed: \(String(describing: error))")
        }
    }

    // MARK: Moods

    /// Adds or removes a mood tag.
    func toggle(_ mood: Mood) {
        var set = Set(selectedMoods)
        if set.remove(mood) == nil { set.insert(mood) }
        selectedMoods = Mood.ordered(set)
    }

    // MARK: Submitting

    /// Live check on the input itself (not the debounced counter): some text or a mood tag, at most
    /// 280 characters, nothing running, not locked by a crisis.
    func canSubmit(_ text: String) -> Bool {
        !isStreaming && !isInputDisabled && !isOverLimitText(text)
            && (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !selectedMoods.isEmpty)
    }

    private func isOverLimitText(_ text: String) -> Bool { text.count > Self.maxLength }

    /// Saves `text` as today's check-in (replacing an earlier one of the same day) and shows the
    /// coach's reply. Returns `false`, changing nothing, when the text is empty, over 280 characters,
    /// locked, already running, or could not be saved. Cancelled by `cancelPending()`.
    @discardableResult
    func submit(_ text: String) async -> Bool {
        guard canSubmit(text) else { return false }
        // Marked streaming now, so a double tap cannot start two runs.
        isStreaming = true
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let moods = selectedMoods
        let task = Task { await perform(trimmed, moods: moods) }
        runTask = task
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func perform(_ text: String, moods: [Mood]) async -> Bool {
        defer { isStreaming = false }
        let moment = now()
        replyText = ""
        saveFailed = false
        // Today's earlier entry, checked joined with this one for a crisis split over two check-ins.
        let previousText = todayEntry.flatMap { calendar.isDate($0.date, inSameDayAs: moment) ? $0.text : nil }

        // 1. The person's text is saved first.
        guard await saveEntry(text: text, moods: moods, reply: nil, at: moment) != nil else {
            saveFailed = true
            return false
        }

        // 2. The reply.
        let slippedToday = await hasSlippedToday(since: calendar.startOfDay(for: moment))
        let reply = await makeReply(
            to: text, moods: moods, previous: previousText, at: moment, slippedToday: slippedToday)
        guard let reply, !Task.isCancelled else {
            // Closed mid-stream: nothing half-finished stays on screen, the text stays saved.
            replyText = ""
            return true
        }
        finish(with: reply, at: moment)

        // 3. The reply is saved with the entry.
        if await saveEntry(text: text, moods: moods, reply: reply.text, at: moment) == nil { saveFailed = true }
        announcer(reply.text)
        return true
    }

    /// The final reply, or `nil` when the run was cancelled before it finished.
    private func makeReply(
        to text: String, moods: [Mood], previous: String?, at moment: Date, slippedToday: Bool
    ) async -> CoachReply? {
        // Crisis, urgent symptoms and medical questions: a fixed reply, with or without a profile.
        if let fixed = coach.fixedReply(forUserText: text, previousUserText: previous) { return fixed }
        guard let snapshot = await snapshot(at: moment) else {
            // No profile to compute progress from: a template, never a model call.
            let kind: FallbackKind = slippedToday ? .eveningSlip : .eveningGood
            return CoachReply(text: catalog.fallback(kind, language: language, index: 0), source: .fallback)
        }
        let task = CoachTask.evening(userText: text, snapshot: snapshot, slippedToday: slippedToday, moods: moods)
        var finished: CoachReply?
        for await event in coach.run(task) {
            switch event {
            // Only text that already passed the safety filter arrives here.
            case .chunk(let chunk): replyText += chunk
            case .finished(let reply): finished = reply
            }
        }
        return finished
    }

    /// A non-AI reply replaces whatever was streamed (the filter may have rejected the rest).
    private func finish(with reply: CoachReply, at moment: Date) {
        replyText = reply.text
        emergencyLine = reply.source == .urgent
            ? catalog.emergencyLine(regionCode: regionCode, language: language) : nil
        if reply.source == .crisis {
            crisisLine = catalog.crisisLine(regionCode: regionCode, language: language)
            lockedDay = calendar.startOfDay(for: moment)
        }
    }

    // MARK: Journal and profile

    /// Replaces today's entry. Keeps the id of an earlier entry of the same day.
    private func saveEntry(text: String, moods: [Mood], reply: String?, at moment: Date) async -> CheckIn? {
        guard let day = calendar.dateInterval(of: .day, for: moment) else { return nil }
        // An earlier entry of the same day keeps its id; yesterday's does not.
        let sameDay = todayEntry.flatMap { calendar.isDate($0.date, inSameDayAs: moment) ? $0 : nil }
        let entry = CheckIn(id: sameDay?.id ?? UUID(), date: moment, text: text, reply: reply, moods: moods)
        do {
            try await journal.replaceCheckIns(on: day, with: entry)
        } catch {
            Self.log.error("Saving the check-in failed: \(String(describing: error))")
            return nil
        }
        todayEntry = entry
        return entry
    }

    /// Any slip or smoke log entry since the start of today.
    private func hasSlippedToday(since start: Date) async -> Bool {
        let slips = (try? await journal.slips()) ?? []
        if slips.contains(where: { $0.date >= start }) { return true }
        let log = (try? await journal.smokeLog()) ?? []
        return log.contains { $0.date >= start }
    }

    private func snapshot(at moment: Date) async -> ProgressSnapshot? {
        guard let profile = try? await profiles.load() else { return nil }
        let slips = (try? await journal.slips()) ?? []
        let current = ProgressCalculator.reachQuitDateIfNeeded(profile: profile, now: moment)
        return ProgressCalculator.snapshot(profile: current, slips: slips, now: moment, calendar: calendar)
    }

    // MARK: Closing

    /// Stops a reply in flight and the typing subscription. Called when the screen disappears.
    func cancelPending() {
        runTask?.cancel()
        warmupTask?.cancel()
        warmupTask = nil
        inputSubscription = nil
        reportWarmUp()
    }
}
