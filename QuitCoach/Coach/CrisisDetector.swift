import Foundation

/// Detects self-harm or suicidal statements in USER text, in every supported language
/// (matching rules are documented on `SafetyTerms`). A false positive only shows crisis
/// resources; a miss is the dangerous failure, so the lists err broad.
///
/// Per sentence (split on `.!?;…` and line breaks):
/// 1. No crisis term → not a crisis.
/// 2. Strip `crisisExceptions`: exact, literal phrases naming a smoking noun ("rauchen wird
///    mich umbringen", "farla finita con le sigarette"). Nothing stripped → crisis.
/// 3. An exception only counts when it is the whole sentence: every word left over must be in
///    `crisisExceptionFiller` ("I", "la", "really", …), punctuation aside. Any other leftover
///    ("and I hope it's quick", "tant mieux", "heute Nacht") → crisis. A leftover crisis term,
///    object/reflexive or method word is checked too, as a second line of defence.
///    Fail safe: when in doubt, it is a crisis. Crisis terms are never removed.
/// Craving idioms ("I'm dying for a cigarette", "this craving is killing me") are not in the lists.
struct CrisisDetector: Sendable {
    private let crisis: [TermPattern]
    private let exceptions: [TermPattern]
    private let objects: [TermPattern]
    private let filler: Set<String>

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        let lists = AppLanguage.allCases.compactMap { terms.lists[$0.rawValue] }
        crisis = lists.flatMap(\.crisis).map { TermPattern($0, context: context) }
        exceptions = lists.flatMap(\.crisisExceptions).map { TermPattern($0, context: context) }
        objects = (lists.flatMap(\.crisisObjects) + lists.flatMap(\.crisisMethods))
            .map { TermPattern($0, context: context) }
        filler = Set(lists.flatMap(\.crisisExceptionFiller).map(TermPattern.normalize))
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    /// `language` is accepted for the interface; all languages are checked because users
    /// may write in a language other than the app's.
    func isCrisis(_ userText: String, language: AppLanguage) -> Bool {
        let sentences = userText
            .components(separatedBy: CharacterSet(charactersIn: ".!?;\u{2026}\n\r"))
            .map(TermPattern.normalize)
        return sentences.contains(where: isCrisisSentence)
    }

    private func isCrisisSentence(_ sentence: String) -> Bool {
        guard crisis.contains(where: { $0.matches(in: sentence) }) else { return false }
        let rest = exceptions.reduce(sentence) { $1.strip(from: $0) }
        if rest == sentence { return true }
        if crisis.contains(where: { $0.matches(in: rest) }) || objects.contains(where: { $0.matches(in: rest) }) {
            return true
        }
        let leftover = rest
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") })
            .map(String.init)
        return leftover.contains { !filler.contains($0) }
    }
}
