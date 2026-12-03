import Combine
import Foundation

@MainActor
protocol ModelDownloading: AnyObject {
    var state: AnyPublisher<ModelState, Never> { get }
    func start()
    func cancel()
    func deleteModel() throws
}

struct RemoteFile: Equatable, Sendable {
    let path: String
    /// nil when the Hub does not declare a size: such a file is always
    /// (re-)fetched, never assumed complete.
    let size: Int64?
}

/// Lists a repo's files and downloads one file at a time, so the service can
/// skip files that are already complete on disk.
protocol ModelFetcher: Sendable {
    func listFiles(repo: String, wifiOnly: Bool) async throws -> [RemoteFile]
    /// Writes the whole file to `destination`; `progress` reports bytes of this file.
    func fetch(
        repo: String,
        file: RemoteFile,
        to destination: URL,
        wifiOnly: Bool,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws
}

/// Downloads the coach model once, Wi-Fi only, and publishes its state.
/// The app keeps working without AI while the state is anything but `.ready`.
@MainActor
final class ModelDownloadService: ModelDownloading {
    nonisolated static let requiredFreeSpace: Int64 = 3_000_000_000
    /// `requiredFreeSpace` in GB, for the "not enough space" message.
    nonisolated static var requiredFreeSpaceGB: Int { Int(requiredFreeSpace / 1_000_000_000) }
    static let defaultRepo = "mlx-community/gemma-4-e2b-it-4bit"
    static let completionMarker = ".download-complete"

    private let fetcher: any ModelFetcher
    private let fileManager: FileManager
    private let freeSpace: () -> Int64
    private let repo: String
    private let modelDirectory: URL

    private let subject: CurrentValueSubject<ModelState, Never>
    /// (run, fraction); values from superseded runs are dropped.
    private let progressSubject = PassthroughSubject<(run: Int, fraction: Double), Never>()
    private var currentRun = 0
    private var progressSubscription: AnyCancellable?
    private var task: Task<Void, Never>?

    /// Combine ↔ async: `state` is a stream of values over time that the UI
    /// and the coach service both observe, so a `CurrentValueSubject` (replays
    /// the latest value to new subscribers) is a better fit than one async result.
    var state: AnyPublisher<ModelState, Never> { subject.eraseToAnyPublisher() }

    init(
        fetcher: any ModelFetcher,
        fileManager: FileManager = .default,
        freeSpace: @escaping () -> Int64 = { ModelDownloadService.deviceFreeSpace(at: .applicationSupportDirectory) },
        repo: String = ModelDownloadService.defaultRepo,
        rootDirectory: URL = URL.applicationSupportDirectory.appending(path: "Models"),
        progressThrottle: TimeInterval = 0.25
    ) {
        self.fetcher = fetcher
        self.fileManager = fileManager
        self.freeSpace = freeSpace
        self.repo = repo
        modelDirectory = rootDirectory.appending(path: repo.split(separator: "/").last.map(String.init) ?? repo)
        subject = CurrentValueSubject(.notDownloaded)

        // Combine ↔ async: the async download reports progress from arbitrary
        // threads via a callback; throttle keeps UI updates to a few per
        // second (leading + latest value), which a plain loop would not give us.
        progressSubscription = progressSubject
            .throttle(for: .seconds(progressThrottle), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] update in
                guard let self, update.run == self.currentRun,
                      case .downloading = self.subject.value else { return }
                self.subject.send(.downloading(fraction: update.fraction))
            }

        if isModelOnDisk { subject.send(.ready(modelDirectory)) }
    }

    /// Free bytes on the volume holding `directory`. The directory is created
    /// first: on a fresh install Application Support may not exist yet, and a
    /// failed lookup must not read as "0 bytes free".
    nonisolated static func deviceFreeSpace(at directory: URL) -> Int64 {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    func start() {
        switch subject.value {
        case .downloading, .ready: return
        case .notDownloaded, .waitingForWiFi, .failed: break
        }
        if isModelOnDisk {
            subject.send(.ready(modelDirectory))
            return
        }
        // Partial files already on disk need no space again.
        let needed = max(0, Self.requiredFreeSpace - bytesOnDisk())
        guard freeSpace() >= needed else {
            subject.send(.failed(.notEnoughSpace))
            return
        }
        do {
            try prepareDirectory()
        } catch {
            subject.send(.failed(.other))
            return
        }
        subject.send(.downloading(fraction: 0))

        // Run token: a cancelled run may still finish late; only the current
        // run may publish state, write files into place or report progress.
        currentRun += 1
        let run = currentRun
        task = Task { [weak self] in
            do {
                try await self?.download(run: run)
                self?.finish(run: run)
            } catch {
                self?.handle(error, run: run)
            }
        }
    }

    /// Fetches every file that is not yet complete on disk, one at a time.
    private func download(run: Int) async throws {
        let fetcher = fetcher
        let repo = repo
        let root = modelDirectory
        removeStalePartFiles()
        let files = try await fetcher.listFiles(repo: repo, wifiOnly: true)
        let total = max(files.reduce(0) { $0 + ($1.size ?? 0) }, 1)
        var completed: Int64 = 0
        // Combine subjects are thread-safe, so the @Sendable callback may feed it.
        nonisolated(unsafe) let progressSubject = progressSubject

        for file in files {
            try Task.checkCancellation()
            let destination = root.appending(path: file.path)
            if let size = file.size, existingSize(at: destination) == size {
                completed += size
                continue
            }
            let temporary = root.appending(path: file.path + ".part-\(run)")
            try fileManager.createDirectory(
                at: temporary.deletingLastPathComponent(), withIntermediateDirectories: true)
            let base = completed
            // Combine ↔ async: the per-file download reports bytes through a
            // @Sendable callback, possibly off the main actor; each value goes
            // into the throttled progress subject tagged with this run.
            try await fetcher.fetch(
                repo: repo, file: file, to: temporary, wifiOnly: true
            ) { bytes in
                let fraction = Double(base + min(max(bytes, 0), file.size ?? 0)) / Double(total)
                progressSubject.send((run, fraction))
            }
            // Move into place only when the file is complete and the run is current.
            try Task.checkCancellation()
            guard run == currentRun else { throw CancellationError() }
            try? fileManager.removeItem(at: destination)
            try fileManager.moveItem(at: temporary, to: destination)
            completed += file.size ?? 0
        }
    }

    func cancel() {
        currentRun += 1
        task?.cancel()
        task = nil
        if case .downloading = subject.value { subject.send(.notDownloaded) }
    }

    func deleteModel() throws {
        cancel()
        if fileManager.fileExists(atPath: modelDirectory.path) {
            try fileManager.removeItem(at: modelDirectory)
        }
        subject.send(.notDownloaded)
    }

    // MARK: - Private

    private var isModelOnDisk: Bool {
        fileManager.fileExists(atPath: modelDirectory.appending(path: Self.completionMarker).path)
    }

    private func existingSize(at url: URL) -> Int64? {
        (try? fileManager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }

    private func bytesOnDisk() -> Int64 {
        guard let enumerator = fileManager.enumerator(at: modelDirectory, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }

    private func removeStalePartFiles() {
        guard let enumerator = fileManager.enumerator(at: modelDirectory, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in enumerator where url.lastPathComponent.contains(".part-") {
            try? fileManager.removeItem(at: url)
        }
    }

    private func prepareDirectory() throws {
        try fileManager.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        var directory = modelDirectory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
    }

    private func finish(run: Int) {
        guard run == currentRun, case .downloading = subject.value else { return }
        task = nil
        let marker = modelDirectory.appending(path: Self.completionMarker)
        guard fileManager.createFile(atPath: marker.path, contents: Data()) else {
            subject.send(.failed(.other))
            return
        }
        subject.send(.ready(modelDirectory))
    }

    private func handle(_ error: Error, run: Int) {
        guard run == currentRun, case .downloading = subject.value else { return } // stale or cancelled
        task = nil
        if error is CancellationError {
            subject.send(.notDownloaded)
        } else if Self.isNetworkUnavailable(error) {
            subject.send(.waitingForWiFi)
        } else {
            subject.send(.failed(error is URLError ? .network : .other))
        }
    }

    /// Offline, or the Wi-Fi-only session refused cellular / Low Data Mode.
    private static func isNetworkUnavailable(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        if urlError.networkUnavailableReason != nil { return true }
        switch urlError.code {
        case .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost,
             .internationalRoamingOff, .timedOut, .cannotConnectToHost, .cannotFindHost:
            return true
        default:
            return false
        }
    }
}
