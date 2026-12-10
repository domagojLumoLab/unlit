import Foundation
import Synchronization
@testable import Unlit

/// Test double for `CoachModel`: emits the given tokens with a fixed delay
/// before each one and can fail after a given number of tokens.
/// Counts calls and records the overlap of streams for concurrency tests.
final class ScriptedCoachModel: CoachModel {
    struct ScriptedError: Error, Equatable {}

    struct Calls: Sendable {
        var load = 0
        var stream = 0
        var activeStreams = 0
        var maxConcurrentStreams = 0
        var lastSystem: String?
        var lastUser: String?
        var lastMaxTokens: Int?
        var unload = 0
        var loadsInFlight = 0
        var idleWaitPriority: TaskPriority?
    }

    let tokens: [String]
    let tokenDelay: Duration
    let loadDelay: Duration
    let failAfter: Int?
    /// False: `load()` runs to the end even when its caller is cancelled (like a real weight load
    /// that ignores cancellation), so a cancel lands after a successful load.
    let cancellableLoad: Bool
    /// How long a cancelled generation keeps running (a real model finishes its GPU step first).
    let windDown: Duration
    private let calls = Mutex(Calls())
    private let producers = Mutex<[Task<Void, Never>]>([])

    init(
        tokens: [String],
        tokenDelay: Duration = .zero,
        loadDelay: Duration = .zero,
        failAfter: Int? = nil,
        cancellableLoad: Bool = true,
        windDown: Duration = .zero
    ) {
        self.windDown = windDown
        self.tokens = tokens
        self.tokenDelay = tokenDelay
        self.loadDelay = loadDelay
        self.failAfter = failAfter
        self.cancellableLoad = cancellableLoad
    }

    var loadCalls: Int { calls.withLock { $0.load } }
    /// A load or a generation is still running (on a real device: work on the GPU).
    var isBusy: Bool { calls.withLock { $0.activeStreams > 0 || $0.loadsInFlight > 0 } }
    var unloadCalls: Int { calls.withLock { $0.unload } }
    var streamCalls: Int { calls.withLock { $0.stream } }
    var maxConcurrentStreams: Int { calls.withLock { $0.maxConcurrentStreams } }
    var lastUser: String? { calls.withLock { $0.lastUser } }
    var lastSystem: String? { calls.withLock { $0.lastSystem } }

    func load() async throws {
        calls.withLock { $0.load += 1; $0.loadsInFlight += 1 }
        defer { calls.withLock { $0.loadsInFlight -= 1 } }
        if cancellableLoad {
            try await Task.sleep(for: loadDelay)
        } else {
            let loadDelay = loadDelay
            await Task { try? await Task.sleep(for: loadDelay) }.value
        }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        calls.withLock {
            $0.stream += 1
            $0.activeStreams += 1
            $0.maxConcurrentStreams = max($0.maxConcurrentStreams, $0.activeStreams)
            $0.lastSystem = system
            $0.lastUser = user
            $0.lastMaxTokens = maxTokens
        }
        let tokens = Array(tokens.prefix(maxTokens))
        let tokenDelay = tokenDelay
        let failAfter = failAfter
        let windDown = windDown
        return AsyncThrowingStream { continuation in
            let task = Task {
                defer { self.calls.withLock { $0.activeStreams -= 1 } }
                do {
                    for (index, token) in tokens.enumerated() {
                        if let failAfter, index == failAfter { throw ScriptedError() }
                        try await Task.sleep(for: tokenDelay)
                        continuation.yield(token)
                    }
                    if let failAfter, failAfter >= tokens.count { throw ScriptedError() }
                    continuation.finish()
                } catch {
                    if windDown > .zero { await Task { try? await Task.sleep(for: windDown) }.value }
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
            self.producers.withLock { $0.append(task) }
        }
    }

    /// The priority of the last `waitUntilIdle()` caller.
    var idleWaitPriority: TaskPriority? { calls.withLock { $0.idleWaitPriority } }

    func waitUntilIdle() async {
        let priority = Task.currentPriority
        calls.withLock { $0.idleWaitPriority = priority }
        let tasks = producers.withLock { $0 }
        for task in tasks { await task.value }
    }

    func unload() async { calls.withLock { $0.unload += 1 } }
}
