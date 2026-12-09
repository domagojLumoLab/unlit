import FoundationModels

/// Whether Apple's on-device model can run the coach on this iPhone. Read once at launch
/// (`AppEnvironment.live()`): the app picks the coach's model from it and does not switch while it runs.
enum AppleIntelligenceStatus: Equatable, Sendable {
    /// Apple's model is on the device and usable: the coach runs on it, no Gemma download.
    case ready
    /// Apple Intelligence is on but its model is still downloading (after turning it on or an iOS update).
    case preparing
    /// The device supports Apple Intelligence, but it is turned off in Settings.
    case turnedOff
    /// The device has no Apple Intelligence (iPhone 15 and older, except 15 Pro).
    case unsupported

    init(_ availability: SystemLanguageModel.Availability) {
        switch availability {
        case .available:
            self = .ready
        case .unavailable(let reason):
            switch reason {
            case .modelNotReady: self = .preparing
            case .appleIntelligenceNotEnabled: self = .turnedOff
            case .deviceNotEligible: self = .unsupported
            @unknown default: self = .unsupported
            }
        }
    }

    /// The status of this device right now.
    static var current: AppleIntelligenceStatus { AppleIntelligenceStatus(SystemLanguageModel.default.availability) }

    /// The 3.5 GB Gemma download is offered only where Apple's model will not run the coach.
    var offersGemmaDownload: Bool {
        switch self {
        case .ready, .preparing: false
        case .turnedOff, .unsupported: true
        }
    }
}
