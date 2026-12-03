import Foundation

/// Detects self-harm or suicidal statements in USER text, in every supported language
/// (matching rules are documented on `SafetyTerms`). Craving idioms such as "I'm dying for a
/// cigarette" or "this craving is killing me" are deliberately not in the lists. A false
/// positive only shows crisis resources; a miss is the dangerous failure, so lists err broad.
struct CrisisDetector: Sendable {
    private let crisis: [TermPattern]
    private let exceptions: [String]

    init(terms: SafetyTerms = SafetyTerms()) {
        let lists = AppLanguage.allCases.compactMap { terms.lists[$0.rawValue] }
        crisis = lists.flatMap(\.crisis).map(TermPattern.init)
        exceptions = lists.flatMap(\.crisisExceptions).map(TermPattern.normalize)
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    /// `language` is accepted for the interface; all languages are checked because users
    /// may write in a language other than the app's.
    func isCrisis(_ userText: String, language: AppLanguage) -> Bool {
        var text = TermPattern.normalize(userText)
        for exception in exceptions where !exception.isEmpty {
            text = text.replacingOccurrences(of: exception, with: " | ")
        }
        return crisis.contains { $0.matches(in: text) }
    }
}
