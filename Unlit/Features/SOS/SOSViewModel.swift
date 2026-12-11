import Combine
import Foundation
import Observation

/// State and actions of the SOS screen: a breathing exercise (see `BreathingViewModel`) and a
/// short chat with the coach. Every coach reply, AI or template, comes from `CoachService`;
/// the only text written here is the turn-limit suggestion.
@MainActor
@Observable
final class SOSViewModel {
    static let maxExchanges = 6
    /// Earlier turns handed to the model with a new message: the previous exchange only.
    static let historyTurns = 2

    private(set) var turns: [ChatTurn] = []
    /// Tokens as they arrive; after `.finished` it holds the final reply text (the template when
    /// the reply was not AI), so no half-streamed text rejected by the safety filter stays around.
    private(set) var streamingText = ""
    private(set) var aiAvailable = false
    /// The phone could run the AI coach but Unlit Pro is not active: the short-tips note says where to get it.
    private(set) var proMissing = false
    private(set) var crisisLine: CrisisLine?
    /// Set by an urgent-symptom reply: the emergency number card. Does not lock the chat.
    private(set) var emergencyLine: EmergencyLine?
    private(set) var isStreaming = false
    /// True once the input has settled on text and the coach can answer it.
    private(set) var coachReady = false
    /// Set by a crisis reply; resets only when a new SOS session (a new view model) opens.
    private(set) var isAILocked = false

    /// The dialer link: only when the line has a number.
    var crisisCallURL: URL? { crisisLine.flatMap(Self.callURL(for:)) }
    var emergencyCallURL: URL? { emergencyLine.flatMap { Self.callURL(phone: $0.phone) } }

    nonisolated static func callURL(for line: CrisisLine) -> URL? { callURL(phone: line.phone) }

    nonisolated static func callURL(phone: String) -> URL? {
        let dialable = phone.filter { $0.isNumber || $0 == "+" }
        guard dialable.contains(where: \.isNumber) else { return nil }
        return URL(string: "tel:\(dialable)")
    }

    /// The catalog's general fallback, shown with every crisis card.
    var helplineURL: URL { catalog.crisisLine(regionCode: nil, language: language).url }

    /// Only a crisis locks the input. After the turn limit it stays on, so a crisis can still be
    /// told; those messages get the crisis check and template replies, never the model.
    var isInputDisabled: Bool { isAILocked }
    var limitReached: Bool { exchanges >= Self.maxExchanges }

    /// One-tap openers, so nobody has to type in a hard moment.
    static let quickReplyTexts = [
        String(localized: "I really want a cigarette"),
        String(localized: "I'm stressed"),
        String(localized: "I just smoked one"),
        String(localized: "I'm out and everyone is smoking"),
    ]

    /// Offered until the first message is sent.
    var quickReplies: [String] {
        turns.contains { $0.role == .user } || isStreaming || isInputDisabled ? [] : Self.quickReplyTexts
    }

    @ObservationIgnored private let coach: CoachService
    @ObservationIgnored private let catalog: ContentCatalog
    @ObservationIgnored private let regionCode: String?
    @ObservationIgnored private let language: AppLanguage
    @ObservationIgnored private let onClose: () -> Void
    @ObservationIgnored private let debounceInput: (AnyPublisher<String, Never>) -> AnyPublisher<String, Never>
    @ObservationIgnored private var exchanges = 0
    /// Posts a VoiceOver announcement. Called once per update, since a second call would interrupt the first.
    @ObservationIgnored private let announcer: @MainActor (String) -> Void
    @ObservationIgnored private var stateSubscription: AnyCancellable?
    @ObservationIgnored private var proSubscription: AnyCancellable?
    @ObservationIgnored private var inputSubscription: AnyCancellable?
    @ObservationIgnored private var sendTask: Task<Void, Never>?
    @ObservationIgnored private var warmupTask: Task<Void, Never>?
    @ObservationIgnored private var warmedHere = false
    @ObservationIgnored private let afterCoachWarmed: @MainActor () -> Void

    /// `scheduler` runs the typing debounce; tests pass a scheduler they control.
    init<S: Scheduler>(
        coach: CoachService,
        catalog: ContentCatalog,
        regionCode: String?,
        language: AppLanguage = .en,
        aiAvailable: AnyPublisher<Bool, Never>,
        proMissing: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher(),
        scheduler: S,
        announcer: @escaping @MainActor (String) -> Void = { _ in },
        afterCoachWarmed: @escaping @MainActor () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self.announcer = announcer
        self.afterCoachWarmed = afterCoachWarmed
        self.coach = coach
        self.catalog = catalog
        self.regionCode = regionCode
        self.language = language
        self.onClose = onClose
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
        catalog: ContentCatalog,
        regionCode: String?,
        language: AppLanguage = .en,
        aiAvailable: AnyPublisher<Bool, Never>,
        proMissing: AnyPublisher<Bool, Never> = Just(false).eraseToAnyPublisher(),
        announcer: @escaping @MainActor (String) -> Void = { _ in },
        afterCoachWarmed: @escaping @MainActor () -> Void = {},
        onClose: @escaping () -> Void
    ) {
        self.init(
            coach: coach, catalog: catalog, regionCode: regionCode, language: language, aiAvailable: aiAvailable, proMissing: proMissing,
            scheduler: DispatchQueue.main, announcer: announcer, afterCoachWarmed: afterCoachWarmed, onClose: onClose)
    }

    /// Best effort only: a running reply keeps this object alive, so `cancelPending()` (called by
    /// `close()` and when the screen disappears) is the real way to stop it.
    isolated deinit {
        sendTask?.cancel()
        warmupTask?.cancel()
    }

    // MARK: Typing

    func bindInput(_ text: AnyPublisher<String, Never>) {
        // Combine ↔ async: keystrokes are a stream over time, so `.debounce(for: 0.3 s)` waits for a
        // pause in typing; only then is the coach shown as ready (and the model warmed up). The
        // reply itself is an async call, started by the explicit send button.
        inputSubscription = debounceInput(text).sink { [weak self] text in
            MainActor.assumeIsolated { self?.inputSettled(text) }
        }
    }

    private func inputSettled(_ text: String) {
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        coachReady = hasText && !isInputDisabled
        if coachReady, aiAvailable {
            // Loads the model while the person is still typing, so the reply starts sooner.
            startWarmUp()
        }
    }

    /// SOS opened: the model loads while the person breathes or types, so the coach is ready to answer.
    func screenOpened() {
        guard aiAvailable, !isInputDisabled else { return }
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

    // MARK: Sending

    func canSend(_ text: String) -> Bool {
        !isStreaming && !isInputDisabled && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Starts `send` in a task this view model owns, so `close()` can cancel it.
    func submit(_ text: String) {
        guard canSend(text) else { return }
        // Marked streaming now, not when the task starts, so a double tap cannot send twice.
        isStreaming = true
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        sendTask = Task { await exchange(trimmed) }
    }

    func send(_ text: String) async {
        guard canSend(text) else { return }
        await exchange(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func exchange(_ trimmed: String) async {
        let history = Array(turns.suffix(Self.historyTurns))
        // A crisis told over two messages ("I want to" / "die") is checked joined, too.
        let previousUserText = turns.last { $0.role == .user }?.text
        turns.append(ChatTurn(role: .user, text: trimmed))
        coachReady = false
        streamingText = ""
        let task = CoachTask.craving(userText: trimmed, history: history)

        // Crisis, urgent symptoms and medical questions get a fixed reply, before and after the
        // turn limit, and never use up one of the model's turns.
        if let fixed = coach.fixedReplyIfNeeded(for: task, previousUserText: previousUserText) {
            isStreaming = false
            finish(with: fixed)
            announcer(fixed.text)
            return
        }
        if limitReached {
            // Past the limit the model is never called.
            isStreaming = false
            let suggestion = Self.limitSuggestion
            streamingText = suggestion
            turns.append(ChatTurn(role: .coach, text: suggestion))
            announcer(suggestion)
            return
        }
        exchanges += 1
        isStreaming = true

        var finished: CoachReply?
        for await event in coach.run(task) {
            switch event {
            // Only text that already passed the safety filter arrives here.
            case .chunk(let chunk): streamingText += chunk
            case .finished(let reply): finished = reply
            }
        }
        isStreaming = false
        guard let reply = finished, !Task.isCancelled else {
            // Closed mid-stream: nothing half-finished stays on screen.
            streamingText = ""
            return
        }
        finish(with: reply)
        if reply.source != .crisis, limitReached {
            let suggestion = Self.limitSuggestion
            turns.append(ChatTurn(role: .coach, text: suggestion))
            // One announcement for both turns: a second one would cut the first off.
            announcer("\(reply.text) \(suggestion)")
        } else {
            announcer(reply.text)
        }
    }

    private static var limitSuggestion: String {
        String(localized: "We have talked for a while. Let's breathe together for a minute, or take a short walk. The wave will pass.")
    }

    /// A non-AI reply replaces whatever was streamed (the filter may have rejected the rest).
    private func finish(with reply: CoachReply) {
        streamingText = reply.text
        turns.append(ChatTurn(role: .coach, text: reply.text))
        if reply.source == .crisis {
            crisisLine = catalog.crisisLine(regionCode: regionCode, language: language)
            isAILocked = true
        }
        if reply.source == .urgent {
            emergencyLine = catalog.emergencyLine(regionCode: regionCode, language: language)
        }
    }

    /// The standing "Need urgent help?" link: shows the crisis card without locking the chat.
    func showHelp() {
        crisisLine = catalog.crisisLine(regionCode: regionCode, language: language)
    }

    // MARK: Closing

    /// Stops a reply in flight and the typing subscription. Also called when the screen disappears.
    func cancelPending() {
        sendTask?.cancel()
        warmupTask?.cancel()
        inputSubscription = nil
        reportWarmUp()
    }

    func close() {
        cancelPending()
        onClose()
    }
}
