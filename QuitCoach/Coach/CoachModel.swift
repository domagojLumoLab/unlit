import Foundation

/// The on-device language model behind the coach. Everything above this
/// protocol (view models, services) stays independent of MLX.
protocol CoachModel: Sendable {
    /// Downloads (if needed) and loads the model into memory.
    func load() async throws
    /// Streams the reply token by token.
    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error>
    /// Returns once every generation started by `stream` has really stopped producing (not just
    /// once its consumer stopped listening). `CoachService` holds its gate until then, so a
    /// cancelled or timed-out generation never overlaps the next one on the GPU.
    func waitUntilIdle() async
    /// Releases the model's memory.
    func unload() async
}

extension CoachModel {
    /// For models whose generations stop as soon as the consumer does.
    func waitUntilIdle() async {}
}
