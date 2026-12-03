import Foundation

/// Where the on-device coach model is in its download life cycle.
enum ModelState: Equatable {
    case notDownloaded
    case waitingForWiFi
    case downloading(fraction: Double)
    case failed(ModelFailure)
    case ready(URL)
}

/// Why a download failed. The UI shows a localized message per reason, so the service never
/// carries display text.
enum ModelFailure: Equatable, Sendable {
    case notEnoughSpace
    /// The connection or the server failed in a way that is not just "offline".
    case network
    case other

    /// A short localized sentence for this reason.
    var message: String {
        switch self {
        case .notEnoughSpace:
            String(localized: "Not enough free space (\(ModelDownloadService.requiredFreeSpaceGB) GB needed).")
        case .network:
            String(localized: "The download did not work. Check your connection and try again.")
        case .other:
            String(localized: "Something went wrong with the model. Please try again.")
        }
    }
}
