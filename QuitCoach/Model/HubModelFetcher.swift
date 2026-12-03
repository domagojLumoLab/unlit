import Foundation
import HuggingFace

/// Downloads a model snapshot with swift-huggingface's `HubClient` over a
/// `URLSession` that refuses expensive (cellular, hotspot) and constrained
/// (Low Data Mode) networks when `wifiOnly` is set.
struct HubModelFetcher: ModelFetcher {
    func download(
        repo: String,
        to directory: URL,
        wifiOnly: Bool,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        guard let repoID = Repo.ID(rawValue: repo) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        let configuration = URLSessionConfiguration.default
        configuration.allowsExpensiveNetworkAccess = !wifiOnly
        configuration.allowsConstrainedNetworkAccess = !wifiOnly
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        // No HubCache: files land as a plain directory the MLX loader can read.
        let client = HubClient(session: session, cache: nil)
        _ = try await client.downloadSnapshot(
            of: repoID,
            to: directory,
            progressHandler: { @MainActor in progress($0.fractionCompleted) }
        )
    }
}
