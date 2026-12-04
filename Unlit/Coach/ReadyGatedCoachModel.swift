import Foundation

/// Wraps the real model so nothing reaches MLX before the download is complete: while
/// `isReady` is false, `load()` throws and `CoachService` answers from templates. Once the
/// completion marker exists the next `load()` goes through, with no relaunch.
struct ReadyGatedCoachModel: CoachModel {
    struct NotReady: Error {}

    let base: any CoachModel
    let isReady: @Sendable () -> Bool

    func load() async throws {
        guard isReady() else { throw NotReady() }
        try await base.load()
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        guard isReady() else { return AsyncThrowingStream { $0.finish(throwing: NotReady()) } }
        return base.stream(system: system, user: user, maxTokens: maxTokens)
    }

    func waitUntilIdle() async { await base.waitUntilIdle() }
    func unload() async { await base.unload() }
}
