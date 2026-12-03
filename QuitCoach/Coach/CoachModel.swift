import Foundation

/// The on-device language model behind the coach. Everything above this
/// protocol (view models, services) stays independent of MLX.
protocol CoachModel: Sendable {
    /// Downloads (if needed) and loads the model into memory.
    func load() async throws
    /// Streams the reply token by token.
    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error>
    /// Releases the model's memory.
    func unload() async
}
