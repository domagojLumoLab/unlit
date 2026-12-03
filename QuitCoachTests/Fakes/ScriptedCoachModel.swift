import Foundation
@testable import QuitCoach

/// Test double for `CoachModel`: emits the given tokens with a fixed delay
/// before each one and can fail after a given number of tokens.
final class ScriptedCoachModel: CoachModel {
    struct ScriptedError: Error, Equatable {}

    let tokens: [String]
    let tokenDelay: Duration
    let loadDelay: Duration
    let failAfter: Int?

    init(
        tokens: [String],
        tokenDelay: Duration = .zero,
        loadDelay: Duration = .zero,
        failAfter: Int? = nil
    ) {
        self.tokens = tokens
        self.tokenDelay = tokenDelay
        self.loadDelay = loadDelay
        self.failAfter = failAfter
    }

    func load() async throws {
        try await Task.sleep(for: loadDelay)
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        let tokens = Array(tokens.prefix(maxTokens))
        let tokenDelay = tokenDelay
        let failAfter = failAfter
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for (index, token) in tokens.enumerated() {
                        if let failAfter, index == failAfter { throw ScriptedError() }
                        try await Task.sleep(for: tokenDelay)
                        continuation.yield(token)
                    }
                    if let failAfter, failAfter >= tokens.count { throw ScriptedError() }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func unload() async {}
}
