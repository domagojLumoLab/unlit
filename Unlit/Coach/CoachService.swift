import Foundation
import os
import Synchronization

enum CoachEvent: Equatable, Sendable {
    /// Text that has already passed `SafetyFilter` (one or more whole sentences). Raw model
    /// output is never emitted.
    case chunk(String)
    case finished(CoachReply)
}

struct CoachReply: Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case ai, fallback, crisis
        /// Urgent symptoms: the text names the emergency number; show the emergency call card.
        case urgent
    }
    var text: String
    var source: Source
}

/// Turns a `CoachTask` into a stream of tokens followed by exactly one `.finished` reply.
///
/// - Crisis in the person's text (the current message, or the previous and current messages
///   joined, see `CrisisDetector`): the model is never called; the crisis template plus the
///   regional crisis line is returned (`.crisis`). Second layer: the system prompt tells the model
///   to answer self-harm talk with `PromptBuilder.crisisSentinel` only; that reply is never shown
///   and becomes the crisis reply too.
/// - Otherwise, urgent symptoms in the person's text (chest pain, stroke signs, coughing blood,
///   fainting; `MedicalDetector`): the model is never called; the `urgentSymptom` template with
///   the regional emergency number is returned (`.urgent`).
/// - Otherwise, a medication, quit-aid or health question in the person's text
///   (`MedicalDetector`): the model is never called; the `medical` template, a referral to a
///   doctor or pharmacist, is returned (`.fallback`).
/// - Model tokens are buffered until a sentence is complete (`.`, `!`, `?` followed by white space,
///   a line break, or the end of the stream). The reply so far is then checked by `SafetyFilter`
///   and only a passing sentence is emitted as a `.chunk`, so no unchecked text reaches a screen.
///   The first failing check stops the generation and yields a template (`.fallback`); the UI
///   replaces the chunks it showed with it. An empty or failed reply, a missing model, no
///   `.finished` within `timeout` (counted from the gate) or within `deadline` (counted from the
///   call, covering warm-up, queue and generation) also yields a template.
/// - `suspend()` (the app went to the background) cancels every generation and the warm-up, and
///   until `resume()` no new one starts: runs answer from templates, `prepare()` does nothing.
///   Cancelled work still leaves through the generation gate and `waitUntilIdle`, so nothing new
///   reaches the GPU while the old generation winds down.
final class CoachService: Sendable {
    static let maxTokens = 200
    static let warmupMaxTokens = 4

    private let model: (any CoachModel)?
    private let catalog: ContentCatalog
    private let filter: SafetyFilter
    private let crisis: CrisisDetector
    private let medical: MedicalDetector
    private let language: AppLanguage
    private let regionCode: String?
    private let timeout: Duration
    private let idleTimeout: Duration
    private let deadline: Duration
    private let builder = PromptBuilder()
    private let warmup = Mutex(WarmupState.idle)
    private let fallbackCounter = Mutex(0)
    /// Runs in flight, cancelled together by `suspend()`.
    private let runs = Mutex<[UInt64: Task<Void, Never>]>([:])
    private let nextRunID = Mutex<UInt64>(0)
    private let suspended = Mutex(false)
    /// One model generation at a time: concurrent `run`s (and the warm-up) queue here in order.
    private let gate = GenerationGate()
    private static let log = Logger(subsystem: "com.lumolab.unlit", category: "coach")

    private enum WarmupState {
        case idle
        case running(Task<Void, Never>)
        case done
    }

    /// `regionCode` picks the crisis line; pass `Locale.current.region?.identifier` at the call site.
    init(
        model: (any CoachModel)?,
        catalog: ContentCatalog,
        filter: SafetyFilter,
        crisis: CrisisDetector,
        medical: MedicalDetector = .bundled,
        language: AppLanguage,
        regionCode: String?,
        timeout: Duration = .seconds(20),
        idleTimeout: Duration = .seconds(10),
        deadline: Duration = .seconds(45)
    ) {
        self.model = model
        self.catalog = catalog
        self.filter = filter
        self.crisis = crisis
        self.medical = medical
        self.language = language
        self.regionCode = regionCode
        self.timeout = timeout
        self.idleTimeout = idleTimeout
        self.deadline = deadline
    }

    // MARK: - Warm-up

    /// The model is loaded and warmed up (by SOS or the check-in). The morning refresh uses the model
    /// only then: loading it on its own made the app stutter.
    var isWarm: Bool {
        warmup.withLock { state in
            if case .done = state { return true }
            return false
        }
    }

    /// Loads the model and runs one short throw-away generation, so the first real reply
    /// is fast (cold first token 8.9 s vs warm 0.6–0.8 s on iPhone 14). Errors are logged,
    /// never thrown. Concurrent callers share one warm-up; after a successful load it never
    /// runs again. A failed load, or a warm-up cut short by `suspend()`, leaves it retryable.
    func prepare() async {
        guard let model, !isSuspended else { return }
        let task: Task<Void, Never>? = warmup.withLock { state in
            switch state {
            case .done:
                return nil
            case .running(let task):
                return task
            case .idle:
                // Created under the lock, so the task cannot finish before `.running` is stored.
                let task = Task { await self.warmUp(model) }
                state = .running(task)
                return task
            }
        }
        await task?.value
    }

    private func warmUp(_ model: any CoachModel) async {
        // The warm-up's load and generation take the same gate as every run, so a run racing
        // `prepare()` at launch can never load the weights twice in parallel.
        do {
            try await gate.acquire()
        } catch {
            warmup.withLock { $0 = .idle }
            return
        }
        var loaded = false
        // Cut short by `suspend()` (or a cancel) at any point: the warm-up did not happen, so the next
        // foreground's `prepare()` must run it again rather than find it `.done`.
        var interrupted = false
        do {
            // Suspended while queued at the gate: no load and no generation in the background. The flag
            // also covers a `suspend()` that ran between `prepare()`'s check and this task being stored
            // (it found no task to cancel).
            try checkStillWanted()
            try await model.load()
            loaded = true
            // Suspended (background) while loading: no throw-away generation on the GPU.
            try checkStillWanted()
            let stream = model.stream(system: builder.system(language: language), user: "Hi", maxTokens: Self.warmupMaxTokens)
            for try await _ in stream {}
            // A stream may end early without throwing when its consumer is cancelled.
            try checkStillWanted()
        } catch {
            interrupted = error is CancellationError || Task.isCancelled || isSuspended
            if !interrupted { Self.log.error("Warm-up failed: \(String(describing: error))") }
        }
        await releaseWhenIdle(model)
        // A failed load or an interrupted warm-up leaves it retryable; a failed generation after a good
        // load does not.
        warmup.withLock { $0 = loaded && !interrupted ? .done : .idle }
    }

    /// Throws when the warm-up was cancelled or the coach is suspended (background).
    private func checkStillWanted() throws {
        try Task.checkCancellation()
        if isSuspended { throw CancellationError() }
    }

    /// Releases the gate only once the model has really stopped generating, so the next queued
    /// generation never starts its prefill while the previous one is still on the GPU. The wait is
    /// bounded by `idleTimeout`: a model whose generation never terminates is logged and abandoned
    /// rather than blocking every later run forever (they would then overlap it).
    private func releaseWhenIdle(_ model: any CoachModel) async {
        // Unstructured tasks, so the wait is not cut short when the calling task was cancelled.
        let finished = OneShotSignal()
        let idle = Task { await model.waitUntilIdle(); finished.fire(true) }
        let timer = Task { [idleTimeout] in
            try? await Task.sleep(for: idleTimeout)
            finished.fire(false)
        }
        let becameIdle = await finished.value()
        idle.cancel()
        timer.cancel()
        if !becameIdle { Self.log.error("Model still generating after \(String(describing: self.idleTimeout)); releasing the gate anyway") }
        gate.release()
    }

    /// Frees the model's memory (Settings deleted it). Takes the generation gate first, so the weights
    /// are never released under a generation in progress, and leaves the warm-up retryable.
    func unloadModel() async {
        guard let model else { return }
        do {
            try await gate.acquire()
        } catch {
            return
        }
        await model.unload()
        warmup.withLock { $0 = .idle }
        gate.release()
    }

    /// Waits for a warm-up already in flight; never starts one.
    private func awaitWarmupInFlight() async {
        let task: Task<Void, Never>? = warmup.withLock { state in
            if case .running(let task) = state { return task }
            return nil
        }
        await task?.value
    }

    // MARK: - Background

    var isSuspended: Bool { suspended.withLock { $0 } }

    /// The app went to the background, where iOS refuses GPU work: cancels every run in flight and
    /// the warm-up, and keeps new runs off the model until `resume()`.
    func suspend() {
        suspended.withLock { $0 = true }
        let inFlight = runs.withLock { Array($0.values) }
        inFlight.forEach { $0.cancel() }
        let warming: Task<Void, Never>? = warmup.withLock { state in
            if case .running(let task) = state { return task }
            return nil
        }
        warming?.cancel()
    }

    /// For the move to the background. iOS lets the app submit GPU work only until its background
    /// handler returns; work still running after that kills the app (MLX: "Insufficient Permission
    /// (to submit GPU work from background)"). `suspend()` only asks the work to stop, and the model
    /// finishes its current step later, so this blocks the caller until the warm-up (its load
    /// included) and every generation have really stopped, at most `timeout`. The work runs off the
    /// main thread, so blocking it here cannot deadlock. Returns false when the time ran out.
    @discardableResult
    func suspendAndWaitUntilIdle(timeout: Duration) -> Bool {
        suspend()
        guard let model else { return true }
        let warming: Task<Void, Never>? = warmup.withLock { state in
            if case .running(let task) = state { return task }
            return nil
        }
        let done = DispatchSemaphore(value: 0)
        // At the caller's priority (the main thread: user-interactive), so the blocked caller never
        // waits behind lower-priority work; awaiting the warm-up and the generations raises theirs too.
        let callerPriority = TaskPriority(rawValue: UInt8(truncatingIfNeeded: qos_class_self().rawValue))
        let waiter = Task.detached(priority: callerPriority) { [gate] in
            await warming?.value
            // The gate is held by a run until its model producer has stopped (`releaseWhenIdle`);
            // runs still queued see `isSuspended` and hand it on at once.
            if (try? await gate.acquire()) != nil { gate.release() }
            await model.waitUntilIdle()
            done.signal()
        }
        let seconds = Double(timeout.components.seconds) + Double(timeout.components.attoseconds) / 1e18
        let stopped = done.wait(timeout: .now() + seconds) == .success
        if !stopped {
            waiter.cancel()
            Self.log.error("Model still busy after \(String(describing: timeout)) on the way to the background")
        }
        return stopped
    }

    /// Back in the foreground: the model may be used again.
    func resume() {
        suspended.withLock { $0 = false }
    }

    // MARK: - Run

    func run(_ task: CoachTask) -> AsyncStream<CoachEvent> {
        AsyncStream { continuation in
            let id = nextRunID.withLock { value in
                defer { value &+= 1 }
                return value
            }
            // Registered under the lock before it can finish, so `suspend()` always sees it.
            runs.withLock { runs in
                runs[id] = Task {
                    let reply = await self.reply(to: task, continuation: continuation)
                    continuation.yield(.finished(reply))
                    continuation.finish()
                    _ = self.runs.withLock { $0.removeValue(forKey: id) }
                }
            }
            if isSuspended { runs.withLock { $0[id] }?.cancel() }
            continuation.onTermination = { [weak self] _ in
                self?.runs.withLock { $0[id] }?.cancel()
            }
        }
    }

    private func reply(to task: CoachTask, continuation: AsyncStream<CoachEvent>.Continuation) async -> CoachReply {
        if let fixed = fixedReplyIfNeeded(for: task) { return fixed }
        guard let model, !isSuspended else { return fallbackReply(for: task) }

        let prompt = builder.user(for: task, language: language)
        let system = builder.system(language: language)
        let race = Race()
        let timeout = timeout
        let work = Task {
            await self.awaitWarmupInFlight()
            do {
                try Task.checkCancellation()
                // Queued here, so an SOS or craving run waits for at most the generation in progress.
                try await self.gate.acquire()
            } catch {
                race.resolve(.failed(String(describing: error)))
                return
            }
            // Suspended (background) while queued: hand the gate on without touching the model.
            if self.isSuspended {
                race.resolve(.failed("suspended"))
                self.gate.release()
                return
            }
            // The timeout measures this run, not the time spent queued behind another generation:
            // it starts once the gate is held (load included).
            let timer = Task {
                do {
                    try await Task.sleep(for: timeout)
                    race.resolve(.timedOut)
                } catch {}
            }
            do {
                try await model.load()
                // A cancelled consumer must not start a generation, even if `load()` ignored cancellation.
                try Task.checkCancellation()
                var revealed = ""
                var pending = ""
                var blocked: String?
                var crisisSignalled = false
                // Checks `revealed + sentences` and emits the sentences only when they pass.
                func reveal(_ sentences: String) -> Bool {
                    guard !sentences.isEmpty else { return true }
                    if case .blocked(let reason) = self.filter.check(
                        reply: revealed + sentences, language: self.language, allowedNumbers: prompt.allowedNumbers) {
                        blocked = reason
                        return false
                    }
                    guard race.emit(sentences, to: continuation) else { return false }
                    revealed += sentences
                    return true
                }
                for try await token in model.stream(system: system, user: prompt.text, maxTokens: Self.maxTokens) {
                    pending += token
                    // Checked before anything is revealed, so the sentinel never reaches a screen.
                    if Self.containsCrisisSentinel(revealed + pending) {
                        crisisSignalled = true
                        break
                    }
                    let split = Self.splitCompleteSentences(pending)
                    pending = split.rest
                    guard reveal(split.complete) else { break }
                }
                if !crisisSignalled, Self.containsCrisisSentinel(revealed + pending) { crisisSignalled = true }
                if !crisisSignalled, blocked == nil, race.isOpen { _ = reveal(pending); pending = "" }
                if crisisSignalled {
                    race.resolve(.crisis)
                } else if let blocked {
                    race.resolve(.failed("blocked: \(blocked)"))
                } else {
                    race.resolve(.completed(revealed))
                }
            } catch {
                race.resolve(.failed(String(describing: error)))
            }
            timer.cancel()
            // Held until the model's producer has really stopped, even after a timeout or cancel.
            await self.releaseWhenIdle(model)
        }
        // Upper bound from the call, covering the warm-up wait, the queue and the generation.
        let deadlineTimer = Task { [deadline] in
            do {
                try await Task.sleep(for: deadline)
                race.resolve(.timedOut)
            } catch {}
        }
        let outcome = await withTaskCancellationHandler {
            await race.value()
        } onCancel: {
            race.resolve(.failed("cancelled"))
        }
        work.cancel()
        deadlineTimer.cancel()

        switch outcome {
        case .completed(let raw):
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                Self.log.notice("Empty model reply, using fallback")
                return fallbackReply(for: task)
            }
            if case .blocked(let reason) = filter.check(reply: text, language: language, allowedNumbers: prompt.allowedNumbers) {
                Self.log.notice("Reply blocked: \(reason)")
                return fallbackReply(for: task)
            }
            return CoachReply(text: text, source: .ai)
        case .failed(let error):
            Self.log.error("Generation failed: \(error)")
            return fallbackReply(for: task)
        case .timedOut:
            Self.log.error("Generation timed out")
            return fallbackReply(for: task)
        case .crisis:
            Self.log.notice("Model signalled a crisis")
            // Only the person's own words can make a crisis; a morning message gets its template.
            return task.userText == nil ? fallbackReply(for: task) : crisisReply()
        }
    }

    /// The model's crisis sentinel, also when it is cut short or decorated ("[crisis]", "CRISIS]").
    static func containsCrisisSentinel(_ text: String) -> Bool {
        let folded = text.uppercased()
        return folded.contains("[CRISIS") || folded.contains("CRISIS]")
    }

    /// Splits off every complete sentence. A `.`, `!` or `?` ends one only when white space follows
    /// (so "3.5" and "18.00" stay whole); a line break always does. The rest waits for more tokens.
    static func splitCompleteSentences(_ text: String) -> (complete: String, rest: String) {
        var end: String.Index?
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if character.isNewline {
                end = next
            } else if ".!?".contains(character), next < text.endIndex, text[next].isWhitespace {
                end = text.index(after: next)
            }
            index = next
        }
        guard let end else { return ("", text) }
        return (String(text[..<end]), String(text[end...]))
    }

    // MARK: - Routing

    /// A fixed answer chosen from the person's text, before and instead of the model.
    enum Route: String, Equatable, Sendable {
        case crisis, urgent, medical
    }

    /// Crisis first, then urgent symptoms, then medical; nil when the model may answer.
    /// `previousUserText` defaults to the last person turn in a craving task's history.
    func route(for task: CoachTask, previousUserText: String? = nil) -> Route? {
        task.userText.flatMap { route(forUserText: $0, previousUserText: previousUserText ?? task.previousUserText) }
    }

    /// `previousUserText`: the person's message before this one (same SOS session, or today's
    /// earlier check-in), checked joined with `text` for a crisis split over two messages.
    func route(forUserText text: String, previousUserText: String? = nil) -> Route? {
        if crisis.isCrisis(text, previous: previousUserText, language: language) { return .crisis }
        switch medical.classify(text, language: language) {
        case .urgent: return .urgent
        case .medical: return .medical
        case nil: return nil
        }
    }

    // MARK: - Templates

    /// The fixed crisis, urgent or medical reply when `task` is routed (`route(for:)`), else nil.
    /// Never calls the model, so the SOS screen can keep checking messages after its turn limit
    /// and does not spend a turn on them.
    func fixedReplyIfNeeded(for task: CoachTask, previousUserText: String? = nil) -> CoachReply? {
        task.userText.flatMap { fixedReply(forUserText: $0, previousUserText: previousUserText ?? task.previousUserText) }
    }

    /// `fixedReplyIfNeeded(for:)` for screens that may not build a full task (the check-in
    /// without a profile still routes crisis, urgent and medical text).
    func fixedReply(forUserText text: String, previousUserText: String? = nil) -> CoachReply? {
        switch route(forUserText: text, previousUserText: previousUserText) {
        case .crisis: crisisReply()
        case .urgent: urgentReply()
        case .medical: medicalReply()
        case nil: nil
        }
    }

    private func nextIndex() -> Int {
        fallbackCounter.withLock { value in
            defer { value &+= 1 }
            return value
        }
    }

    private func crisisReply() -> CoachReply {
        let line = catalog.crisisLine(regionCode: regionCode, language: language)
        let template = catalog.fallback(.crisis, language: language, index: nextIndex())
        let text = template.contains("{phone}")
            ? template.replacingOccurrences(of: "{phone}", with: line.phone)
            : "\(template) \(line.name): \(line.phone)"
        return CoachReply(text: text, source: .crisis)
    }

    private func urgentReply() -> CoachReply {
        let line = catalog.emergencyLine(regionCode: regionCode, language: language)
        let template = catalog.fallback(.urgentSymptom, language: language, index: nextIndex())
        return CoachReply(text: template.replacingOccurrences(of: "{phone}", with: line.phone), source: .urgent)
    }

    private func medicalReply() -> CoachReply {
        CoachReply(text: catalog.fallback(.medical, language: language, index: nextIndex()), source: .fallback)
    }

    /// The template reply for `task`, with no model involved (background refresh, no AI).
    func templateReply(for task: CoachTask) -> CoachReply { fallbackReply(for: task) }

    private func fallbackReply(for task: CoachTask) -> CoachReply {
        let text: String
        switch task {
        case let .morning(snapshot, profile, fact, tip):
            let template = catalog.fallback(.morning, language: language, index: snapshot.daysSmokeFree)
            let reason = profile.reasons.first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ".!?;,:"))
            text = Self.render(template, values: [
                "day": "\(snapshot.daysSmokeFree)",
                "money": CoachFormat.money(snapshot.moneySaved, currencyCode: profile.currencyCode, language: language),
                "reason": reason,
                "fact": fact?.text(in: language),
            ]) + (tip.map { " " + $0 } ?? "")
        case .craving:
            text = catalog.fallback(.craving, language: language, index: nextIndex())
        case .evening(_, _, let slippedToday, _):
            text = catalog.fallback(slippedToday ? .eveningSlip : .eveningGood, language: language, index: nextIndex())
        }
        return CoachReply(text: text, source: .fallback)
    }

    /// Substitutes `{key}` placeholders. A sentence whose placeholder has no value (nil or
    /// empty) is dropped whole, so no dangling "Your reason: ." or double spaces remain.
    static func render(_ template: String, values: [String: String?]) -> String {
        var sentences: [String] = []
        var current = ""
        let characters = Array(template)
        for (index, character) in characters.enumerated() {
            current.append(character)
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            if ".!?".contains(character), next?.isWhitespace ?? true {
                sentences.append(current)
                current = ""
            }
        }
        sentences.append(current)

        return sentences.compactMap { sentence -> String? in
            var result = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !result.isEmpty else { return nil }
            for (key, value) in values where result.contains("{\(key)}") {
                guard let value, !value.isEmpty else { return nil }
                result = result.replacingOccurrences(of: "{\(key)}", with: value)
            }
            return result
        }
        .joined(separator: " ")
    }
}

private extension CoachTask {
    /// What the person typed, checked for a crisis before any generation.
    var userText: String? {
        switch self {
        case .morning: nil
        case .craving(let text, _), .evening(let text, _, _, _): text
        }
    }

    /// The person's last message in a craving task's history, for the split-crisis check.
    var previousUserText: String? {
        guard case .craving(_, let history) = self else { return nil }
        return history.last { $0.role == .user }?.text
    }
}

/// FIFO mutual exclusion for model generations. Waiting is cancellation-aware: a cancelled
/// waiter leaves the queue and throws `CancellationError` without ever holding the gate.
private final class GenerationGate: Sendable {
    private struct Waiter {
        let id: UInt64
        let continuation: CheckedContinuation<Void, Error>
    }

    private struct State: ~Copyable {
        var busy = false
        var nextID: UInt64 = 0
        var waiters: [Waiter] = []
    }

    private let state = Mutex(State())

    func acquire() async throws {
        let id = state.withLock { state in
            defer { state.nextID += 1 }
            return state.nextID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                enum Action { case run, cancel, wait }
                let action = state.withLock { state -> Action in
                    // Checked under the lock, so a cancellation that already ran `onCancel` is seen here.
                    if Task.isCancelled { return .cancel }
                    if !state.busy {
                        state.busy = true
                        return .run
                    }
                    state.waiters.append(Waiter(id: id, continuation: continuation))
                    return .wait
                }
                switch action {
                case .run: continuation.resume()
                case .cancel: continuation.resume(throwing: CancellationError())
                case .wait: break
                }
            }
        } onCancel: {
            let waiter = state.withLock { state -> Waiter? in
                guard let index = state.waiters.firstIndex(where: { $0.id == id }) else { return nil }
                return state.waiters.remove(at: index)
            }
            waiter?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Hands the gate to the next waiter, or frees it.
    func release() {
        let next = state.withLock { state -> Waiter? in
            if state.waiters.isEmpty {
                state.busy = false
                return nil
            }
            return state.waiters.removeFirst()
        }
        next?.continuation.resume()
    }
}

/// Fires once with the first value; later `fire`s are ignored.
private final class OneShotSignal: Sendable {
    private struct State: ~Copyable {
        var value: Bool?
        var waiter: CheckedContinuation<Bool, Never>?
    }

    private let state = Mutex(State())

    func fire(_ value: Bool) {
        let waiter: CheckedContinuation<Bool, Never>? = state.withLock { state in
            guard state.value == nil else { return nil }
            state.value = value
            defer { state.waiter = nil }
            return state.waiter
        }
        waiter?.resume(returning: value)
    }

    func value() async -> Bool {
        await withCheckedContinuation { continuation in
            let ready: Bool? = state.withLock { state in
                if let value = state.value { return value }
                state.waiter = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}

/// First outcome wins: generation result, error, timeout or cancellation. Tokens are only
/// forwarded while no outcome exists, so none can follow the final reply. The waiter does not
/// depend on the generation task finishing, so a model that ignores cancellation (or a slow
/// warm-up/load) cannot hold the reply past the timeout.
private final class Race: Sendable {
    enum Outcome: Equatable, Sendable {
        case completed(String)
        case failed(String)
        case timedOut
        /// The model answered with `PromptBuilder.crisisSentinel`.
        case crisis
    }

    private struct State: ~Copyable {
        var outcome: Outcome?
        var waiter: CheckedContinuation<Outcome, Never>?
    }

    private let state = Mutex(State())

    func emit(_ token: String, to continuation: AsyncStream<CoachEvent>.Continuation) -> Bool {
        state.withLock { state in
            guard state.outcome == nil else { return false }
            continuation.yield(.chunk(token))
            return true
        }
    }

    var isOpen: Bool { state.withLock { $0.outcome == nil } }

    func resolve(_ outcome: Outcome) {
        let waiter: CheckedContinuation<Outcome, Never>? = state.withLock { state in
            guard state.outcome == nil else { return nil }
            state.outcome = outcome
            defer { state.waiter = nil }
            return state.waiter
        }
        waiter?.resume(returning: outcome)
    }

    func value() async -> Outcome {
        await withCheckedContinuation { continuation in
            let ready: Outcome? = state.withLock { state in
                if let outcome = state.outcome { return outcome }
                state.waiter = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}
