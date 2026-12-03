import Foundation

/// Where the on-device coach model is in its download life cycle.
enum ModelState: Equatable {
    case notDownloaded
    case waitingForWiFi
    case downloading(fraction: Double)
    case failed(String)
    case ready(URL)
}
