import Foundation
import os
import Synchronization

/// Wraps the real model so its weights are only loaded on a device with room for them. Gemma 4 E2B
/// peaks at about 3.5 GB on its first run and stays near 2.8 GB (iPhone 14, docs/gate-result.md).
/// On a 4 GB iPhone (11 Pro, 12, 13) iOS lets the app use only about 2.5 GB, so loading it there
/// gets the app killed. Without room, `load()` throws and `CoachService` answers from templates.
final class MemoryGatedCoachModel: CoachModel {
    struct NotEnoughMemory: Error {
        let availableBytes: Int
    }

    /// Headroom needed before the first load: the steady 2.8 GB plus a margin for the first run.
    static let requiredBytes = 3 * 1_073_741_824

    let base: any CoachModel
    /// `os_proc_available_memory()`: 0 where there is no limit (simulator), which counts as room.
    let availableBytes: @Sendable () -> Int
    /// Set once the base has loaded; after that headroom is low by design and no longer checked.
    private let loaded = Mutex(false)
    private static let log = Logger(subsystem: "com.lumolab.unlit", category: "coach")

    init(base: any CoachModel, availableBytes: @escaping @Sendable () -> Int) {
        self.base = base
        self.availableBytes = availableBytes
    }

    /// Whether a device with this much headroom (`os_proc_available_memory()`) can hold the model.
    static func fits(availableBytes: Int) -> Bool { availableBytes == 0 || availableBytes >= requiredBytes }

    func load() async throws {
        if !loaded.withLock({ $0 }) {
            let available = availableBytes()
            guard Self.fits(availableBytes: available) else {
                Self.log.notice("Not loading the model: \(available / 1_048_576) MB available")
                throw NotEnoughMemory(availableBytes: available)
            }
        }
        try await base.load()
        loaded.withLock { $0 = true }
    }

    func stream(system: String, user: String, maxTokens: Int) -> AsyncThrowingStream<String, Error> {
        guard loaded.withLock({ $0 }) else {
            return AsyncThrowingStream { $0.finish(throwing: NotEnoughMemory(availableBytes: availableBytes())) }
        }
        return base.stream(system: system, user: user, maxTokens: maxTokens)
    }

    func waitUntilIdle() async { await base.waitUntilIdle() }

    func unload() async {
        loaded.withLock { $0 = false }
        await base.unload()
    }
}
