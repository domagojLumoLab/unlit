import Combine
import Foundation
import Testing
@testable import Unlit

private final class FakeFetcher: ModelFetcher, @unchecked Sendable {
    var files = [RemoteFile(path: "config.json", size: 100), RemoteFile(path: "sub/weights.bin", size: 300)]
    /// Per-call sleep before the fetch finishes (non-cooperative: cancellation is swallowed).
    var delays: [Duration] = []
    var failOnce: (path: String, error: Error)?
    var listError: Error?
    private(set) var fetched: [String] = []
    private(set) var wifiOnlyValues: [Bool] = []

    func listFiles(repo: String, wifiOnly: Bool) async throws -> [RemoteFile] {
        wifiOnlyValues.append(wifiOnly)
        if let listError { throw listError }
        return files
    }

    func fetch(
        repo: String, file: RemoteFile, to destination: URL, wifiOnly: Bool,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        fetched.append(file.path)
        let call = fetched.count - 1
        let size = file.size ?? 0
        progress(size / 2)
        try? await Task.sleep(for: call < delays.count ? delays[call] : .milliseconds(40))
        if let failure = failOnce, failure.path == file.path {
            failOnce = nil
            throw failure.error
        }
        progress(size)
        try Data(count: Int(size)).write(to: destination)
    }
}

@MainActor
struct ModelDownloadServiceTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "ModelDownloadServiceTests-\(UUID().uuidString)")

    private let defaults = UserDefaults(suiteName: "ModelDownloadServiceTests-\(UUID().uuidString)")!

    private func makeService(
        _ fetcher: FakeFetcher, freeSpace: Int64 = 10_000_000_000,
        wifi: AnyPublisher<Bool, Never> = Empty().eraseToAnyPublisher()
    ) -> ModelDownloadService {
        ModelDownloadService(
            fetcher: fetcher, freeSpace: { freeSpace },
            rootDirectory: root, progressThrottle: 0.01, defaults: defaults, wifiAvailable: wifi)
    }

    // MARK: - Final review I-4: resume

    @Test func waitingForWiFi_resumesWhenWiFiAppears() async {
        let fetcher = FakeFetcher()
        fetcher.failOnce = ("sub/weights.bin", URLError(.notConnectedToInternet))
        let wifi = PassthroughSubject<Bool, Never>()
        let service = makeService(fetcher, wifi: wifi.eraseToAnyPublisher())
        service.start()
        _ = await waitFor(service) { $0 == .waitingForWiFi }
        wifi.send(false) // still cellular: nothing happens
        try? await Task.sleep(for: .milliseconds(100))
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin"])

        wifi.send(true)
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        guard case .ready = final else { Issue.record("not ready: \(final)"); return }
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin", "sub/weights.bin"])
    }

    @Test func relaunch_resumeIfNeeded_continuesAWantedDownload() async {
        let fetcher = FakeFetcher()
        fetcher.failOnce = ("sub/weights.bin", URLError(.networkConnectionLost))
        let first = makeService(fetcher)
        first.start()
        _ = await waitFor(first) { $0 == .waitingForWiFi }

        // A new process: the state starts as .notDownloaded, the "wanted" flag survives.
        let second = makeService(fetcher)
        second.resumeIfNeeded()
        let final = await waitFor(second) { if case .ready = $0 { true } else { false } }
        guard case .ready = final else { Issue.record("not ready: \(final)"); return }
        // config.json was already complete and is not fetched again.
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin", "sub/weights.bin"])
    }

    @Test func resumeIfNeeded_neverStartsADownloadNobodyAskedFor() async {
        let fetcher = FakeFetcher()
        let wifi = PassthroughSubject<Bool, Never>()
        let service = makeService(fetcher, wifi: wifi.eraseToAnyPublisher())
        service.resumeIfNeeded()
        wifi.send(true)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(fetcher.fetched.isEmpty)
        #expect(fetcher.wifiOnlyValues.isEmpty)
    }

    @Test func cancelledOrDeleted_doesNotResume() async throws {
        let fetcher = FakeFetcher()
        fetcher.delays = [.milliseconds(300)]
        let wifi = PassthroughSubject<Bool, Never>()
        let service = makeService(fetcher, wifi: wifi.eraseToAnyPublisher())
        service.start()
        try? await Task.sleep(for: .milliseconds(20))
        service.cancel()
        wifi.send(true)
        service.resumeIfNeeded()
        try? await Task.sleep(for: .milliseconds(50))
        var latest: ModelState = .downloading(fraction: 0)
        let sub = service.state.sink { latest = $0 }
        #expect(latest == .notDownloaded)

        service.start()
        _ = await waitFor(service) { if case .ready = $0 { true } else { false } }
        try service.deleteModel()
        service.resumeIfNeeded()
        wifi.send(true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(latest == .notDownloaded)
        sub.cancel()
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
        let service = makeService(fetcher)
        var seen: [ModelState] = []
        let cancellable = service.state.sink { seen.append($0) }
        service.start()
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        cancellable.cancel()

        #expect(seen.first == .notDownloaded)
        #expect(seen.contains(.downloading(fraction: 0.625)))
        guard case .ready(let url) = final else { Issue.record("not ready: \(final)"); return }
        #expect(FileManager.default.fileExists(atPath: url.appending(path: "sub/weights.bin").path))
        #expect((try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true)
        #expect(fetcher.wifiOnlyValues == [true])
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin"])
    }

    @Test func progress_publishesDownloadedAndTotalBytes() async {
        let fetcher = FakeFetcher()
        let service = makeService(fetcher)
        var seen: [DownloadBytes] = []
        let cancellable = service.bytes.sink { if let bytes = $0 { seen.append(bytes) } }
        service.start()
        _ = await waitFor(service) { if case .ready = $0 { true } else { false } }
        cancellable.cancel()

        #expect(seen.allSatisfy { $0.total == 400 })
        #expect(seen.contains(DownloadBytes(downloaded: 250, total: 400)))
    }

    @Test func noSpace_failsBeforeDownloading() {
        let fetcher = FakeFetcher()
        let service = makeService(fetcher, freeSpace: 1_000_000_000)
        service.start()
        var latest: ModelState = .notDownloaded
        _ = service.state.sink { latest = $0 }
        #expect(latest == .failed(.notEnoughSpace))
        #expect(fetcher.fetched.isEmpty)
    }

    @Test func fetcherThrowsOffline_goesToWaitingForWiFi() async {
        let fetcher = FakeFetcher()
        fetcher.listError = URLError(.notConnectedToInternet)
        let service = makeService(fetcher)
        service.start()
        let final = await waitFor(service) { $0 == .waitingForWiFi }
        #expect(final == .waitingForWiFi)
    }

    private struct OtherError: Error {}

    @Test func serverError_failsAsNetwork_otherErrorAsOther() async {
        let network = FakeFetcher()
        network.listError = URLError(.badServerResponse)
        let a = makeService(network)
        a.start()
        let first = await waitFor(a) { if case .failed = $0 { true } else { false } }
        #expect(first == .failed(.network))

        let other = FakeFetcher()
        other.listError = OtherError()
        let b = makeService(other)
        b.start()
        let second = await waitFor(b) { if case .failed = $0 { true } else { false } }
        #expect(second == .failed(.other))
    }

    @Test func restartAfterFailure_resumes_withoutRefetchingCompleteFiles() async {
        let fetcher = FakeFetcher()
        fetcher.failOnce = ("sub/weights.bin", URLError(.networkConnectionLost))
        let service = makeService(fetcher)
        service.start()
        _ = await waitFor(service) { $0 == .waitingForWiFi }
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin"])

        service.start()
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        guard case .ready = final else { Issue.record("not ready: \(final)"); return }
        // config.json was complete on disk and is not fetched again.
        #expect(fetcher.fetched == ["config.json", "sub/weights.bin", "sub/weights.bin"])
    }

    @Test func partialFile_isNotTreatedAsComplete() async throws {
        let fetcher = FakeFetcher()
        let service = makeService(fetcher)
        let dir = root.appending(path: "gemma-4-e2b-it-4bit")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(count: 50).write(to: dir.appending(path: "config.json")) // wrong size
        service.start()
        _ = await waitFor(service) { if case .ready = $0 { true } else { false } }
        #expect(fetcher.fetched.contains("config.json"))
    }

    @Test func cancelThenImmediateStart_lateOldRunDoesNotCorruptState() async {
        let fetcher = FakeFetcher()
        // Old run's first fetch ends late (and normally); the new run's is slower still.
        fetcher.delays = [.milliseconds(80), .milliseconds(400), .milliseconds(40)]
        let service = makeService(fetcher)
        var seen: [ModelState] = []
        let cancellable = service.state.sink { seen.append($0) }
        service.start()
        try? await Task.sleep(for: .milliseconds(20))
        service.cancel()
        service.start()
        try? await Task.sleep(for: .milliseconds(200)) // old run has finished by now
        guard case .downloading = seen.last else {
            Issue.record("old run changed state: \(String(describing: seen.last))"); return
        }
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        cancellable.cancel()
        guard case .ready = final else { Issue.record("not ready: \(final)"); return }
        // After the restart, state never went back to 0.x progress from the old run
        // nor to notDownloaded: sequence is notDownloaded, d(0), notDownloaded (cancel), d(0), ...
        let cancelIndex = seen.dropFirst().firstIndex(of: .notDownloaded) ?? 0
        let afterRestart = seen.dropFirst(cancelIndex + 2) // skip cancel and the new run's d(0)
        #expect(!afterRestart.contains(.notDownloaded), "\(seen)")
    }

    @Test func unknownSizeFile_isFetchedNotSilentlyOmitted_andNeverSkipped() async throws {
        let fetcher = FakeFetcher()
        fetcher.files = [RemoteFile(path: "config.json", size: 100), RemoteFile(path: "tokenizer.json", size: nil)]
        let dir = root.appending(path: "gemma-4-e2b-it-4bit")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Already on disk, but with no declared size it cannot be proven complete.
        try Data(count: 10).write(to: dir.appending(path: "tokenizer.json"))
        let service = makeService(fetcher)
        service.start()
        let final = await waitFor(service) { if case .ready = $0 { true } else { false } }
        guard case .ready(let url) = final else { Issue.record("not ready: \(final)"); return }
        #expect(fetcher.fetched == ["config.json", "tokenizer.json"])
        #expect(FileManager.default.fileExists(atPath: url.appending(path: "tokenizer.json").path))
    }

    @Test func deviceFreeSpace_createsMissingDirectory() {
        let missing = root.appending(path: "fresh/Application Support")
        #expect(!FileManager.default.fileExists(atPath: missing.path))
        #expect(ModelDownloadService.deviceFreeSpace(at: missing) > 0)
    }

    @Test func existingModelOnDisk_isReadyImmediately() async {
        let fetcher = FakeFetcher()
        let first = makeService(fetcher)
        first.start()
        _ = await waitFor(first) { if case .ready = $0 { true } else { false } }

        let second = makeService(fetcher)
        var latest: ModelState = .notDownloaded
        _ = second.state.sink { latest = $0 }
        guard case .ready = latest else { Issue.record("expected ready: \(latest)"); return }
        #expect(fetcher.fetched.count == 2)
    }
}
