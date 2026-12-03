import Combine
import Foundation

@MainActor
protocol ModelDownloading: AnyObject {
    var state: AnyPublisher<ModelState, Never> { get }
    func start()
    func cancel()
    func deleteModel() throws
}

protocol ModelFetcher: Sendable {
    func download(
        repo: String,
        to directory: URL,
        wifiOnly: Bool,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws
}

/// Downloads the coach model once, Wi-Fi only, and publishes its state.
/// The app keeps working without AI while the state is anything but `.ready`.
@MainActor
final class ModelDownloadService: ModelDownloading {
    static let requiredFreeSpace: Int64 = 3_000_000_000
    static let defaultRepo = "mlx-community/gemma-4-e2b-it-4bit"
    private static let completionMarker = ".download-complete"

    private let fetcher: any ModelFetcher
    private let fileManager: FileManager
    private let freeSpace: () -> Int64
    private let repo: String
    private let modelDirectory: URL

    private let subject: CurrentValueSubject<ModelState, Never>
    private let progressSubject = PassthroughSubject<Double, Never>()
    private var progressSubscription: AnyCancellable?
    private var task: Task<Void, Never>?

    /// Combine ↔ async: `state` is a stream of values over time that the UI
    /// and the coach service both observe, so a `CurrentValueSubject` (replays
    /// the latest value to new subscribers) is a better fit than one async result.
    var state: AnyPublisher<ModelState, Never> { subject.eraseToAnyPublisher() }

    init(
        fetcher: any ModelFetcher,
        fileManager: FileManager = .default,
        freeSpace: @escaping () -> Int64 = ModelDownloadService.deviceFreeSpace,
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
            .sink { [weak self] fraction in
                guard let self, case .downloading = self.subject.value else { return }
                self.subject.send(.downloading(fraction: fraction))
            }

        if isModelOnDisk { subject.send(.ready(modelDirectory)) }
    }

    nonisolated static func deviceFreeSpace() -> Int64 {
        let values = try? URL.applicationSupportDirectory
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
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
        guard freeSpace() >= Self.requiredFreeSpace else {
            subject.send(.failed("Nema dovoljno slobodnog prostora. Potrebno je 3 GB."))
            return
        }
        do {
            try prepareDirectory()
        } catch {
            subject.send(.failed("Mapu za model nije moguće stvoriti."))
            return
        }
        subject.send(.downloading(fraction: 0))

        let fetcher = fetcher
        let repo = repo
        let directory = modelDirectory
        // Combine ↔ async: the callback is @Sendable and may run off the main
        // actor; Combine subjects are thread-safe, so it can feed the subject.
        nonisolated(unsafe) let progressSubject = progressSubject
        task = Task { [weak self] in
            do {
                try await fetcher.download(repo: repo, to: directory, wifiOnly: true) { fraction in
                    progressSubject.send(min(max(fraction, 0), 1))
                }
                self?.finish()
            } catch {
                self?.handle(error)
            }
        }
    }

    func cancel() {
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

    private func prepareDirectory() throws {
        try fileManager.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        var directory = modelDirectory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
    }

    private func finish() {
        guard case .downloading = subject.value else { return }
        task = nil
        let marker = modelDirectory.appending(path: Self.completionMarker)
        guard fileManager.createFile(atPath: marker.path, contents: Data()) else {
            subject.send(.failed("Spremanje modela nije uspjelo."))
            return
        }
        subject.send(.ready(modelDirectory))
    }

    private func handle(_ error: Error) {
        guard case .downloading = subject.value else { return } // cancelled
        task = nil
        if error is CancellationError {
            subject.send(.notDownloaded)
        } else if Self.isNetworkUnavailable(error) {
            subject.send(.waitingForWiFi)
        } else {
            subject.send(.failed("Preuzimanje nije uspjelo. Pokušaj ponovno."))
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
