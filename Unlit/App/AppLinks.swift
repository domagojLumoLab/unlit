import Foundation

/// Links the paywall, Settings and the App Store listing show.
enum AppLinks {
    /// Apple's standard licence agreement (used unless a custom EULA is set in App Store Connect).
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// The project site, published from `site/` with GitHub Pages.
    static let site = URL(string: "https://domagojlumolab.github.io/unlit/")!
    static let privacyPolicy = site.appending(path: "privacy.html")
    static let support = site.appending(path: "support.html")
    static let supportEmail = "domagoj@lumo-lab.com"

    enum MailKind: String { case feedback, idea }

    /// A draft in the person's mail app. Only the app and iOS version are filled in, so a reply can
    /// tell which build it is about; nothing is sent until they tap Send.
    static func feedbackMail(_ kind: MailKind, appVersion: String, systemVersion: String) -> URL {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = supportEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "Unlit: \(kind.rawValue)"),
            URLQueryItem(name: "body", value: "\n\n\n—\nUnlit \(appVersion), iOS \(systemVersion)"),
        ]
        return parts.url!
    }

    /// The same, with this build's versions.
    static func feedbackMail(_ kind: MailKind) -> URL {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return feedbackMail(
            kind,
            appVersion: AboutContent(info: Bundle.main.infoDictionary, licenseText: nil).versionText,
            systemVersion: "\(os.majorVersion).\(os.minorVersion)")
    }
}
