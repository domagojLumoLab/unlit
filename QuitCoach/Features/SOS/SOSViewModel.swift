import Combine
import Foundation
import Observation

/// State and actions of the SOS screen: a breathing exercise (see `BreathingViewModel`) and a
/// short chat with the coach. Every coach reply, AI or template, comes from `CoachService`;
/// the only text written here is the turn-limit suggestion.
@MainActor
@Observable
final class SOSViewModel {
    /// A coach turn for VoiceOver; `id` makes two identical texts in a row still announce.
    struct Announcement: Equatable {
        let id: Int
        let text: String
    }

    static let maxExchanges = 6
    /// Earlier turns handed to the model with a new message: the previous exchange only.
    static let historyTurns = 2

    private(set) var turns: [ChatTurn] = []
    /// Tokens as they arrive; after `.finished` it holds the final reply text (the template when
    /// the reply was not AI), so no half-streamed text rejected by the safety filter stays around.
    private(set) var streamingText = ""
    private(set) var aiAvailable = false
    private(set) var crisisLine: CrisisLine?
    private(set) var isStreaming = false
    /// True once the input has settled on text and the coach can answer it.
    private(set) var coachReady = false
    private(set) var announcement: Announcement?
    /// Set by a crisis reply; resets only when a new SOS session (a new view model) opens.
    private(set) var isAILocked = false

    /// The dialer link: only when the line has a number.
    var crisisCallURL: URL? { crisisLine.flatMap(Self.callURL(for:)) }

    nonisolated static func callURL(for line: CrisisLine) -> URL? {
        let dialable = line.phone.filter { $0.isNumber || $0 == "+" }
        guard dialable.contains(where: \.isNumber) else { return nil }
        return URL(string: "tel:\(dialable)")
    }

    /// The catalog's general fallback, shown with every crisis card.
    var helplineURL: URL { catalog.crisisLine(regionCode: nil).url }

    var isInputDisabled: Bool { isAILocked || exchanges >= Self.maxExchanges }
    var limitReached: Bool { exchanges >= Self.maxExchanges }

    @ObservationIgnored private let coach: CoachService
    @ObservationIgnored private let catalog: ContentCatalog
    @ObservationIgnored private let regionCode: String?
    @ObservationIgnored private let onClose: () -> Void
    @ObservationIgnored private let debounceInput: (AnyPublisher<String, Never>) -> AnyPublisher<String, Never>
    @ObservationIgnored private var exchanges = 0
    @ObservationIgnored private var announcements = 0
    @ObservationIgnored private var stateSubscription: AnyCancellable?
    @ObservationIgnored private var inputSubscription: AnyCancellable?
    @ObservationIgnored private var sendTask: Task<Void, Never>?
    @ObservationIgnored private var warmupTask: Task<Void, Never>?

    /// `scheduler` runs the typing debounce; tests pass a scheduler they control.
    init<S: Scheduler>(
        coach: CoachService,
        catalog: ContentCatalog,
        regionCode: String?,
        modelState: AnyPublisher<ModelState, Never>,
        scheduler: S,
        onClose: @escaping () -> Void
    ) {
        self.coach = coach
        self.catalog = catalog
        self.regionCode = regionCode
        self.onClose = onClose
        debounceInput = { $0.debounce(for: .seconds(0.3), scheduler: scheduler).eraseToAnyPublisher() }
        // Combine ↔ async: the download state is a long-lived stream, so a subscription keeps
        // `aiAvailable` current for the whole session. The publisher emits on the main queue.
        stateSubscription = modelState.sink { [weak self] state in
            MainActor.assumeIsolated {
                if case .ready = state { self?.aiAvailable = true } else { self?.aiAvailable = false }
            }
        }
    }

    convenience init(
        coach: CoachService,
        catalog: ContentCatalog,
        regionCode: String?,
        modelState: AnyPublisher<ModelState, Never>,
        onClose: @escaping () -> Void
    ) {
        self.init(
            coach: coach, catalog: catalog, regionCode: regionCode, modelState: modelState,
            scheduler: DispatchQueue.main, onClose: onClose)
    }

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
        if coachReady, aiAvailable, warmupTask == nil {
            // Loads the model while the person is still typing, so the reply starts sooner.
            warmupTask = Task { [coach] in await coach.prepare() }
        }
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
        turns.append(ChatTurn(role: .user, text: trimmed))
        exchanges += 1
        coachReady = false
        streamingText = ""
        isStreaming = true

        var finished: CoachReply?
        for await event in coach.run(.craving(userText: trimmed, history: history)) {
            switch event {
            case .token(let token): streamingText += token
            case .finished(let reply): finished = reply
            }
        }
        isStreaming = false
        guard let reply = finished, !Task.isCancelled else {
            // Closed mid-stream: nothing half-finished stays on screen.
            streamingText = ""
            return
        }
        // A reply that is not AI replaces whatever was streamed (the filter may have rejected it).
        streamingText = reply.text
        turns.append(ChatTurn(role: .coach, text: reply.text))
        announce(reply.text)
        if reply.source == .crisis {
            crisisLine = catalog.crisisLine(regionCode: regionCode)
            isAILocked = true
        } else if limitReached {
            let suggestion = String(localized: "We have talked for a while. Let's breathe together for a minute, or take a short walk. The wave will pass.")
            turns.append(ChatTurn(role: .coach, text: suggestion))
            announce(suggestion)
        }
    }

    // MARK: Closing

    func close() {
        sendTask?.cancel()
        warmupTask?.cancel()
        inputSubscription = nil
        onClose()
    }

    private func announce(_ text: String) {
        announcements += 1
        announcement = Announcement(id: announcements, text: text)
    }
}
