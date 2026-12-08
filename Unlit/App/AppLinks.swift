import Foundation

/// Links the paywall and the App Store listing must show.
enum AppLinks {
    /// Apple's standard licence agreement (used unless a custom EULA is set in App Store Connect).
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// OWNER: replace with the published privacy policy before release (docs/open-items.md).
    static let privacyPolicy = URL(string: "https://www.apple.com/legal/privacy/")!
}
