import Foundation
import HuggingFace

/// Lists and downloads single files with swift-huggingface's `HubClient` over a
/// `URLSession` that refuses expensive (cellular, hotspot) and constrained
/// (Low Data Mode) networks when `wifiOnly` is set. File-by-file granularity
/// lets `ModelDownloadService` skip files that are already complete.
struct HubModelFetcher: ModelFetcher {
    func listFiles(repo: String, wifiOnly: Bool) async throws -> [RemoteFile] {
        let repoID = try Self.repoID(repo)
        let (client, session) = Self.makeClient(wifiOnly: wifiOnly)
        defer { session.finishTasksAndInvalidate() }
        return try await client.listFiles(in: repoID).compactMap { entry in
            guard entry.type == .file else { return nil }
            // Unknown size stays in the list (fail closed): it is always fetched.
            return RemoteFile(path: entry.path, size: entry.effectiveSize.map(Int64.init))
        }
    }

    func fetch(
        repo: String,
        file: RemoteFile,
        to destination: URL,
        wifiOnly: Bool,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let repoID = try Self.repoID(repo)
        let (client, session) = Self.makeClient(wifiOnly: wifiOnly)
        defer { session.finishTasksAndInvalidate() }

        // Combine ↔ async: HubClient reports through a `Progress` object, not
        // an async sequence; a small polling task turns it into callbacks that
        // the service feeds into its Combine progress pipeline.
        let tracker = Progress(totalUnitCount: file.size ?? -1)
        let poller = Task {
            while !Task.isCancelled {
                progress(tracker.completedUnitCount)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { poller.cancel() }
        _ = try await client.downloadFile(
            at: file.path, from: repoID, to: destination, progress: tracker)
    }

    private static func repoID(_ repo: String) throws -> Repo.ID {
        guard let id = Repo.ID(rawValue: repo) else { throw CocoaError(.fileReadInvalidFileName) }
        return id
    }

    private static func makeClient(wifiOnly: Bool) -> (HubClient, URLSession) {
        let configuration = URLSessionConfiguration.default
        configuration.allowsExpensiveNetworkAccess = !wifiOnly
        configuration.allowsConstrainedNetworkAccess = !wifiOnly
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        // No HubCache: files land as plain files the MLX loader can read.
        return (HubClient(session: session, cache: nil), session)
    }
}
