import Foundation
import MLXLLM
import MLXLMCommon
import Synchronization

/// `CoachModel` backed by mlx-swift-lm. Loads the model text-only through
/// `MLXLLM` (Gemma 4's vision/audio weights are dropped on load).
final class MLXCoachModel: CoachModel {
    enum CoachModelError: Error {
        case notLoaded
    }

    private let modelID: String
    private let modelDirectory: URL
    private let localModelDirectory: URL?
    private let container = Mutex<ModelContainer?>(nil)

    /// - Parameter localModelDirectory: a finished download (the URL from
    ///   `ModelState.ready`). When set, loading reads from it and never touches
    ///   the network; when nil (Model Lab) the Hub downloader fetches into
    ///   `modelDirectory`.
    init(modelID: String, modelDirectory: URL, localModelDirectory: URL? = nil) {
        self.modelID = modelID
        self.modelDirectory = modelDirectory
        self.localModelDirectory = localModelDirectory
    }

    func load() async throws {
        if container.withLock({ $0 }) != nil { return }
        // Registry entries carry model-specific settings (e.g. Gemma 4's
        // `<turn|>` end-of-turn token); unknown ids get a plain configuration.
        let configuration = LLMRegistry.shared.configuration(id: modelID)
        let loaded = try await loadModelContainer(
            from: localModelDirectory.map { LocalDirectoryDownloader(directory: $0) }
                ?? HubDownloader(cacheDirectory: modelDirectory),
            using: TransformersTokenizerLoader(),
            configuration: configuration
        )
        container.withLock { $0 = loaded }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        let loaded = container.withLock { $0 }
        return AsyncThrowingStream { continuation in
            guard let loaded else {
                continuation.finish(throwing: CoachModelError.notLoaded)
                return
            }
            let task = Task {
                let session = ChatSession(
                    loaded,
                    instructions: system,
                    generateParameters: GenerateParameters(
                        maxTokens: maxTokens, temperature: 0.7, topP: 0.9),
                    // Without this Gemma 4 spends the whole token budget "thinking".
                    additionalContext: ["enable_thinking": false]
                )
                do {
                    for try await chunk in session.streamResponse(to: user) {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func unload() async {
        container.withLock { $0 = nil }
    }
}
