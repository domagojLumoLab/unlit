import Foundation

/// Detects medication, quit-aid and serious-health questions in USER text, in every supported
/// language, so the coach answers them with the `medical` template and never asks the model.
///
/// A match on any language's `medical` or `substitutes` list counts (same matching rules as
/// `SafetyFilter`, documented on `SafetyTerms`). The lists err broad: a false positive only
/// shows a kind referral to a doctor or pharmacist; a miss lets a 2B model improvise health advice.
/// Crisis detection runs first (`CoachService`), so a crisis message never reaches this check.
struct MedicalDetector: Sendable {
    private let patterns: [TermPattern]

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        let lists = AppLanguage.allCases.compactMap { terms.lists[$0.rawValue] }
        patterns = (lists.flatMap(\.medical) + lists.flatMap(\.substitutes))
            .map { TermPattern($0, context: context) }
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    /// The bundled lists, compiled once.
    static let bundled = MedicalDetector()

    /// `language` is accepted for the interface; all languages are checked.
    func isMedical(_ userText: String, language: AppLanguage) -> Bool {
        let text = TermPattern.normalize(userText)
        return patterns.contains { $0.matches(in: text) }
    }
}
