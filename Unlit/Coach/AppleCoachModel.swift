import Foundation
import FoundationModels
import Synchronization

/// The coach on Apple's on-device model (Foundation Models), used when Apple Intelligence is ready at
/// launch. Only `SystemLanguageModel.default`: nothing leaves the phone. Its errors (a guardrail refusal,
/// an unsupported language, a full context) are thrown, so `CoachService` answers from templates.
final class AppleCoachModel: CoachModel {
    struct NotAvailable: Error {}

    /// A session warmed up by `load()`, so the first reply starts sooner. Each reply uses its own session:
    /// the coach keeps no conversation between requests.
    private let warmSession = Mutex<LanguageModelSession?>(nil)

    func load() async throws {
        guard SystemLanguageModel.default.isAvailable else { throw NotAvailable() }
        let session = LanguageModelSession()
        session.prewarm()
        warmSession.withLock { $0 = session }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        let snapshots = AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    let session = LanguageModelSession(instructions: system)
                    let options = GenerationOptions(maximumResponseTokens: maxTokens)
                    for try await snapshot in session.streamResponse(to: user, options: options) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        return SnapshotDeltas.pieces(snapshots)
    }

    func unload() async {
        warmSession.withLock { $0 = nil }
    }
}

/// Apple streams the whole reply so far on every update; `CoachModel.stream` yields pieces to append.
enum SnapshotDeltas {
    /// Yields only what each snapshot adds to the previous one. A snapshot that does not extend the
    /// previous one (the model rewrote its reply) yields nothing and becomes the new baseline, so no
    /// text is ever repeated. Errors pass through.
    static func pieces(_ snapshots: AsyncThrowingStream<String, Error>) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                var previous = ""
                do {
                    for try await snapshot in snapshots {
                        if snapshot.hasPrefix(previous), snapshot.count > previous.count {
                            continuation.yield(String(snapshot.dropFirst(previous.count)))
                        }
                        previous = snapshot
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
