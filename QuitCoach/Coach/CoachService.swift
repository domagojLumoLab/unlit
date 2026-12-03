import Foundation
import os
import Synchronization

enum CoachEvent: Equatable, Sendable {
    case token(String)
    case finished(CoachReply)
}

struct CoachReply: Equatable, Sendable {
    enum Source: Equatable, Sendable { case ai, fallback, crisis }
    var text: String
    var source: Source
}

/// Turns a `CoachTask` into a stream of tokens followed by exactly one `.finished` reply.
///
/// - Crisis in the person's text: the model is never called; the crisis template plus the
///   regional crisis line is returned (`.crisis`).
/// - Tokens are forwarded as they arrive, but the whole reply is checked by `SafetyFilter`
///   at the end. A blocked, empty or failed reply, a missing model, or no `.finished` within
///   `timeout` yields a template (`.fallback`); the UI replaces the streamed text with it.
final class CoachService: Sendable {
    static let maxTokens = 200
    static let warmupMaxTokens = 4

    private let model: (any CoachModel)?
    private let catalog: ContentCatalog
    private let filter: SafetyFilter
    private let crisis: CrisisDetector
    private let language: AppLanguage
    private let regionCode: String?
    private let timeout: Duration
    private let idleTimeout: Duration
    private let builder = PromptBuilder()
    private let warmup = Mutex(WarmupState.idle)
    private let fallbackCounter = Mutex(0)
    /// One model generation at a time: concurrent `run`s (and the warm-up) queue here in order.
    private let gate = GenerationGate()
    private static let log = Logger(subsystem: "com.lumolab.quitcoach", category: "coach")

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
        language: AppLanguage,
        regionCode: String?,
        timeout: Duration = .seconds(20),
        idleTimeout: Duration = .seconds(10)
    ) {
        self.model = model
        self.catalog = catalog
        self.filter = filter
        self.crisis = crisis
        self.language = language
        self.regionCode = regionCode
        self.timeout = timeout
        self.idleTimeout = idleTimeout
    }

    // MARK: - Warm-up

    /// Loads the model and runs one short throw-away generation, so the first real reply
    /// is fast (cold first token 8.9 s vs warm 0.6–0.8 s on iPhone 14). Errors are logged,
    /// never thrown. Concurrent callers share one warm-up; after a successful load it never
    /// runs again. A failed load leaves it retryable.
    func prepare() async {
        guard let model else { return }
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
        do {
            try await model.load()
            loaded = true
            let stream = model.stream(system: builder.system(language: language), user: "Hi", maxTokens: Self.warmupMaxTokens)
            for try await _ in stream {}
        } catch {
            Self.log.error("Warm-up failed: \(String(describing: error))")
        }
        await releaseWhenIdle(model)
        // A failed load leaves it retryable; a failed generation after a good load does not.
        warmup.withLock { $0 = loaded ? .done : .idle }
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

    /// Waits for a warm-up already in flight; never starts one.
    private func awaitWarmupInFlight() async {
        let task: Task<Void, Never>? = warmup.withLock { state in
            if case .running(let task) = state { return task }
            return nil
        }
        await task?.value
    }

    // MARK: - Run

    func run(_ task: CoachTask) -> AsyncStream<CoachEvent> {
        AsyncStream { continuation in
            let work = Task {
                let reply = await self.reply(to: task, continuation: continuation)
                continuation.yield(.finished(reply))
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    private func reply(to task: CoachTask, continuation: AsyncStream<CoachEvent>.Continuation) async -> CoachReply {
        if let text = task.userText, crisis.isCrisis(text, language: language) {
            return crisisReply()
        }
        guard let model else { return fallbackReply(for: task) }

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
                var text = ""
                for try await token in model.stream(system: system, user: prompt.text, maxTokens: Self.maxTokens) {
                    guard race.emit(token, to: continuation) else { break }
                    text += token
                }
                race.resolve(.completed(text))
            } catch {
                race.resolve(.failed(String(describing: error)))
            }
            timer.cancel()
            // Held until the model's producer has really stopped, even after a timeout or cancel.
            await self.releaseWhenIdle(model)
        }
        let outcome = await withTaskCancellationHandler {
            await race.value()
        } onCancel: {
            race.resolve(.failed("cancelled"))
        }
        work.cancel()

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
        }
    }

    // MARK: - Templates

    private func nextIndex() -> Int {
        fallbackCounter.withLock { value in
            defer { value &+= 1 }
            return value
        }
    }

    private func crisisReply() -> CoachReply {
        let line = catalog.crisisLine(regionCode: regionCode)
        let template = catalog.fallback(.crisis, language: language, index: nextIndex())
        let text = template.contains("{phone}")
            ? template.replacingOccurrences(of: "{phone}", with: line.phone)
            : "\(template) \(line.name): \(line.phone)"
        return CoachReply(text: text, source: .crisis)
    }

    /// The template reply for `task`, with no model involved (background refresh, no AI).
    func templateReply(for task: CoachTask) -> CoachReply { fallbackReply(for: task) }

    private func fallbackReply(for task: CoachTask) -> CoachReply {
        let text: String
        switch task {
        case let .morning(snapshot, profile, fact):
            let template = catalog.fallback(.morning, language: language, index: snapshot.daysSmokeFree)
            let reason = profile.reasons.first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ".!?;,:"))
            text = Self.render(template, values: [
                "day": "\(snapshot.daysSmokeFree)",
                "money": CoachFormat.money(snapshot.moneySaved, currencyCode: profile.currencyCode, language: language),
                "reason": reason,
                "fact": fact?.text(in: language),
            ])
        case .craving:
            text = catalog.fallback(.craving, language: language, index: nextIndex())
        case .evening:
            text = catalog.fallback(.eveningGood, language: language, index: nextIndex())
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
        case .craving(let text, _), .evening(let text, _): text
        }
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
    }

    private struct State: ~Copyable {
        var outcome: Outcome?
        var waiter: CheckedContinuation<Outcome, Never>?
    }

    private let state = Mutex(State())

    func emit(_ token: String, to continuation: AsyncStream<CoachEvent>.Continuation) -> Bool {
        state.withLock { state in
            guard state.outcome == nil else { return false }
            continuation.yield(.token(token))
            return true
        }
    }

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
