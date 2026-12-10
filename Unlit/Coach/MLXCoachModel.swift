import Foundation
import MLX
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
    /// The single in-flight load; concurrent `load()` callers await it instead of loading again.
    private let loading = Mutex<Task<Void, Error>?>(nil)
    private let generations = Mutex<[Task<Void, Never>]>([])

    /// MLX keeps freed GPU buffers (activations, finished KV caches) in a cache whose limit defaults to
    /// the whole memory limit, so after a few generations the app sat near 4 GB on an iPhone 14 instead
    /// of the weights' ~2.8 GB. A small cache gives that memory back; MLX's docs note small caches
    /// (a few MB) usually generate just as fast.
    static let gpuCacheLimit = 32 * 1_048_576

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
        // Created under the lock, so two callers can never start two loads of the weights.
        let task = loading.withLock { current -> Task<Void, Error> in
            if let current { return current }
            let task = Task { try await self.performLoad() }
            current = task
            return task
        }
        // The load itself is unstructured: one caller being cancelled must not cancel it for the others.
        try await task.value
    }

    private func performLoad() async throws {
        defer { loading.withLock { $0 = nil } }
        if container.withLock({ $0 }) != nil { return }
        // Registry entries carry model-specific settings (e.g. Gemma 4's
        // `<turn|>` end-of-turn token); unknown ids get a plain configuration.
        Memory.cacheLimit = Self.gpuCacheLimit
        let configuration = LLMRegistry.shared.configuration(id: modelID)
        let loaded = try await loadModelContainer(
            from: localModelDirectory.map { LocalDirectoryDownloader(directory: $0) }
                ?? HubDownloader(cacheDirectory: modelDirectory),
            using: TransformersTokenizerLoader(),
            configuration: configuration
        )
        container.withLock { $0 = loaded }
    }

    func waitUntilIdle() async {
        let tasks = generations.withLock { $0 }
        for task in tasks { await task.value }
        generations.withLock { current in current.removeAll { task in tasks.contains { $0 == task } } }
        // A generation that has stopped may still have GPU work queued: the token iterator evaluates
        // the next token ahead with `asyncEval`. Waiting for the GPU stream to drain makes "idle" mean
        // idle on the GPU too, so nothing is scheduled after the app reaches the background (where
        // iOS aborts it: kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted).
        // Only once weights were loaded: touching MLX before that initializes Metal (see `unload`).
        if container.withLock({ $0 }) != nil { Stream.gpu.synchronize() }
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
                // The consumer may be gone (cancel, timeout), but ChatSession's own generation task
                // is still winding down on the GPU. It runs inside `cache.update`
                // (ChatSession.swift:913), which holds the session's cache lock until
                // `await generation.task.value` (:1418) returns, i.e. until the MLX generation has
                // really stopped. `synchronize()` (:1528) waits for that same lock, so this task,
                // which `waitUntilIdle` awaits, ends only after the GPU work has.
                await session.synchronize()
            }
            continuation.onTermination = { _ in task.cancel() }
            generations.withLock { $0.append(task) }
        }
    }

    func unload() async {
        let wasLoaded = container.withLock { loaded in
            defer { loaded = nil }
            return loaded != nil
        }
        // Nothing loaded means MLX was never started: touching it then initializes Metal, which
        // aborts on a device without one (the simulator, when a lock unloads the coach at launch).
        guard wasLoaded else { return }
        // The weights' buffers go back to the system, not into MLX's cache.
        Memory.clearCache()
    }
}
