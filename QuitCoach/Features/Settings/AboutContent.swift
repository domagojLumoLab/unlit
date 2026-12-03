import Foundation

/// What the About screen shows: version, the model attribution with the full license text, and the
/// medical note. Built from plain values so it can be tested without a view.
struct AboutContent: Equatable {
    static let attribution = String(localized: "This app uses the Gemma model by Google, licensed under Apache 2.0")
    static let medicalNote = String(localized: "This app is not medical advice. If you have a health concern or take medication, ask a doctor or pharmacist.")
    static let licenseResource = "Gemma-Apache-2.0"
    private static let licensePointer = "The full text of the Apache License 2.0 is available at https://www.apache.org/licenses/LICENSE-2.0"

    /// "1.2 (34)": `CFBundleShortVersionString` plus the build number.
    let versionText: String
    let licenseText: String

    init(info: [String: Any]?, licenseText: String?) {
        let version = info?["CFBundleShortVersionString"] as? String
        let build = info?["CFBundleVersion"] as? String
        switch (version, build) {
        case let (version?, build?): versionText = "\(version) (\(build))"
        case let (version?, nil): versionText = version
        case let (nil, build?): versionText = build
        case (nil, nil): versionText = "?"
        }
        self.licenseText = licenseText ?? Self.licensePointer
    }

    /// Reads the bundled license file; a missing file degrades to a pointer to the official text.
    static func load(bundle: Bundle = .main, resource: String = licenseResource) -> AboutContent {
        let text = bundle.url(forResource: resource, withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return AboutContent(info: bundle.infoDictionary, licenseText: text)
    }
}
