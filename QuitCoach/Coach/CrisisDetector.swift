import Foundation

/// Detects self-harm or suicidal statements in USER text, in every supported language
/// (matching rules are documented on `SafetyTerms`). A false positive only shows crisis
/// resources; a miss is the dangerous failure, so the lists err broad.
///
/// Per sentence (split on `.!?;…` and line breaks):
/// 1. No crisis term → not a crisis.
/// 2. Strip `crisisExceptions`: exact, literal phrases naming a smoking noun ("rauchen wird
///    mich umbringen", "farla finita con le sigarette"). Nothing stripped → crisis.
/// 3. Still a crisis if the rest of the sentence matches a crisis term, an object or reflexive
///    ("vita", "tout", "me stesso", "mich") or a method word ("pills", "exhaust", "corda"), so
///    "farla finita con il fumo e con la vita" and "killing myself with cigarettes and pills"
///    are flagged. Fail safe: when in doubt, it is a crisis. Crisis terms are never removed.
/// Craving idioms ("I'm dying for a cigarette", "this craving is killing me") are not in the lists.
struct CrisisDetector: Sendable {
    private let crisis: [TermPattern]
    private let exceptions: [TermPattern]
    private let objects: [TermPattern]

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        let lists = AppLanguage.allCases.compactMap { terms.lists[$0.rawValue] }
        crisis = lists.flatMap(\.crisis).map { TermPattern($0, context: context) }
        exceptions = lists.flatMap(\.crisisExceptions).map { TermPattern($0, context: context) }
        objects = (lists.flatMap(\.crisisObjects) + lists.flatMap(\.crisisMethods))
            .map { TermPattern($0, context: context) }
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
        return crisis.contains { $0.matches(in: rest) } || objects.contains { $0.matches(in: rest) }
    }
}
