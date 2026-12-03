import Foundation

enum AppLanguage: String, CaseIterable, Sendable {
    case en, de, fr, es, it

    /// Picks the first supported language from BCP-47 identifiers (e.g. "de-AT");
    /// anything unsupported resolves to English.
    static func resolve(preferred: [String]) -> AppLanguage {
        for identifier in preferred {
            let code = identifier
                .split(whereSeparator: { $0 == "-" || $0 == "_" })
                .first
                .map { String($0).lowercased() } ?? ""
            if let language = AppLanguage(rawValue: code) { return language }
        }
        return .en
    }
}
