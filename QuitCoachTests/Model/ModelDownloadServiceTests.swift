import Combine
import Foundation
import Testing
@testable import QuitCoach

private final class FakeFetcher: ModelFetcher, @unchecked Sendable {
    var fractions: [Double] = []
    var error: Error?
    private(set) var calls = 0
    private(set) var wifiOnlyValues: [Bool] = []

    func download(
        repo: String, to directory: URL, wifiOnly: Bool,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        calls += 1
        wifiOnlyValues.append(wifiOnly)
        for fraction in fractions {
            progress(fraction)
            try await Task.sleep(for: .milliseconds(40))
        }
        if let error { throw error }
        try Data("x".utf8).write(to: directory.appending(path: "config.json"))
    }
}

@MainActor
struct ModelDownloadServiceTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "ModelDownloadServiceTests-\(UUID().uuidString)")

    private func makeService(
        _ fetcher: FakeFetcher, freeSpace: Int64 = 10_000_000_000
    ) -> ModelDownloadService {
        ModelDownloadService(
            fetcher: fetcher, freeSpace: { freeSpace },
            rootDirectory: root, progressThrottle: 0.01)
    }

    private func waitFor(
        _ service: ModelDownloadService, _ matches: @escaping (ModelState) -> Bool
    ) async -> ModelState {
        var latest: ModelState = .notDownloaded
        var cancellable: AnyCancellable?
        cancellable = service.state.sink { latest = $0 }
        for _ in 0..<200 where !matches(latest) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        cancellable?.cancel()
        return latest
    }

    @Test func progress_publishesFractions_thenReady() async {
        let fetcher = FakeFetcher()
        fetcher.fractions = [0.25, 0.5, 1.0]
        let service = makeService(fetcher)
        var seen: [ModelState] = []
        let cancellable = service.state.sink { seen.append($0) }
        service.start()
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        cancellable.cancel()

        #expect(seen.first == .notDownloaded)
        #expect(seen.contains(.downloading(fraction: 0.5)))
        guard case .ready(let url) = final else { Issue.record("not ready: \(final)"); return }
        #expect(FileManager.default.fileExists(atPath: url.appending(path: "config.json").path))
        #expect((try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true)
        #expect(fetcher.wifiOnlyValues == [true])
    }

    @Test func noSpace_failsBeforeDownloading() {
        let fetcher = FakeFetcher()
        let service = makeService(fetcher, freeSpace: 1_000_000_000)
        service.start()
        var latest: ModelState = .notDownloaded
        _ = service.state.sink { latest = $0 }
        guard case .failed = latest else { Issue.record("expected failed: \(latest)"); return }
        #expect(fetcher.calls == 0)
    }

    @Test func fetcherThrowsOffline_goesToWaitingForWiFi() async {
        let fetcher = FakeFetcher()
        fetcher.error = URLError(.notConnectedToInternet)
        let service = makeService(fetcher)
        service.start()
        let final = await waitFor(service) { $0 == .waitingForWiFi }
        #expect(final == .waitingForWiFi)
    }

    @Test func restartAfterFailure_resumes() async {
        let fetcher = FakeFetcher()
        fetcher.error = URLError(.notConnectedToInternet)
        let service = makeService(fetcher)
        service.start()
        _ = await waitFor(service) { $0 == .waitingForWiFi }

        fetcher.error = nil
        service.start()
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        guard case .ready = final else { Issue.record("not ready: \(final)"); return }
        #expect(fetcher.calls == 2)
    }

    @Test func existingModelOnDisk_isReadyImmediately() async {
        let fetcher = FakeFetcher()
        fetcher.fractions = [1.0]
        let first = makeService(fetcher)
        first.start()
        _ = await waitFor(first) { if case .ready = $0 { true } else { false } }

        let second = makeService(fetcher)
        var latest: ModelState = .notDownloaded
        _ = second.state.sink { latest = $0 }
        guard case .ready = latest else { Issue.record("expected ready: \(latest)"); return }
        #expect(fetcher.calls == 1)
    }
}
