import Foundation

/// Detects self-harm or suicidal statements in USER text, in every supported language
/// (matching rules are documented on `SafetyTerms`). A false positive only shows crisis
/// resources; a miss is the dangerous failure, so the lists err broad.
///
/// 1. Each sentence (split on `.!?;…` and line breaks) is checked for a crisis term. None in
///    any sentence → not a crisis.
/// 2. `crisisExceptions` are stripped from a sentence that has one: exact, literal phrases
///    naming a smoking noun ("rauchen wird mich umbringen", "farla finita con le sigarette") or
///    quitting before dying ("voglio smettere prima di morire").
///    Nothing stripped, or a crisis term, object/reflexive or method word left → crisis.
/// 3. An exception only counts when it is the user's WHOLE MESSAGE. Once any sentence was
///    cleared by an exception, every word of every sentence (exception phrases aside) must be
///    in `crisisExceptionFiller` of the language whose exception matched ("I", "la", "really").
///    Any other word anywhere ("and I hope it's quick", "Tant mieux.", a second line) → crisis.
///    Filler is never merged across languages: German "die" is not filler in an English
///    message. Exceptions from two languages must both accept every leftover word.
///    Fail safe: when in doubt, it is a crisis. Crisis terms are never removed.
/// 4. A disclosure split over two messages ("I want to" / "die") is caught by
///    `isCrisis(_:previous:language:)`, which also checks the previous and the current message
///    joined. In the joined check rule 3 does not apply: an exception cleared in an earlier
///    message is not re-judged by the words of the next one; a crisis term (or object or method
///    left next to an exception) still counts.
/// Craving idioms ("I'm dying for a cigarette", "this craving is killing me") are not in the lists.
struct CrisisDetector: Sendable {
    /// One language's exceptions with the only words allowed around them.
    private struct ExceptionRules: Sendable {
        let exceptions: [TermPattern]
        let filler: Set<String>

        /// Longest first, so "das rauchen wird mich umbringen" goes before its own tail.
        func strip(from text: String) -> String {
            exceptions.reduce(text) { $1.strip(from: $0) }
        }
    }

    private let crisis: [TermPattern]
    private let rules: [ExceptionRules]
    private let objects: [TermPattern]

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        let lists = AppLanguage.allCases.compactMap { terms.lists[$0.rawValue] }
        crisis = lists.flatMap(\.crisis).map { TermPattern($0, context: context) }
        rules = lists.map { list in
            ExceptionRules(
                exceptions: list.crisisExceptions
                    .sorted { $0.count > $1.count }
                    .map { TermPattern($0, context: context) },
                filler: Set(list.crisisExceptionFiller.map(TermPattern.normalize)))
        }
        objects = (lists.flatMap(\.crisisObjects) + lists.flatMap(\.crisisMethods))
            .map { TermPattern($0, context: context) }
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    /// `language` is accepted for the interface; all languages are checked because users
    /// may write in a language other than the app's.
    func isCrisis(_ userText: String, language: AppLanguage) -> Bool {
        evaluate(userText, wholeMessageRule: true)
    }

    /// The current message alone, and the previous and current messages joined with a space, so a
    /// sentence split over two sends ("I want to" / "die", "Ich will" / "tot sein") is caught.
    func isCrisis(_ userText: String, previous: String?, language: AppLanguage) -> Bool {
        if isCrisis(userText, language: language) { return true }
        guard let previous, !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return evaluate(previous + " " + userText, wholeMessageRule: false)
    }

    private func evaluate(_ userText: String, wholeMessageRule: Bool) -> Bool {
        let sentences = userText
            .components(separatedBy: CharacterSet(charactersIn: ".!?;\u{2026}\n\r"))
            .map(TermPattern.normalize)

        var hasCrisisTerm = false
        // Filler every leftover word must belong to: nil until an exception has matched.
        var allowed: Set<String>?
        var leftover: [Substring] = []
        for sentence in sentences {
            var rest = sentence
            for rule in rules {
                let stripped = rule.strip(from: rest)
                guard stripped != rest else { continue }
                allowed = allowed?.intersection(rule.filler) ?? rule.filler
                rest = stripped
            }
            if crisis.contains(where: { $0.matches(in: sentence) }) {
                hasCrisisTerm = true
                if rest == sentence { return true }
                if isFlagged(rest) { return true }
            }
            leftover += rest.split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") })
        }
        guard hasCrisisTerm, wholeMessageRule else { return false }
        // Every crisis sentence was cleared by an exception: it holds only for the whole message.
        let filler = allowed ?? []
        return leftover.contains { !filler.contains(String($0)) }
    }

    private func isFlagged(_ rest: String) -> Bool {
        crisis.contains(where: { $0.matches(in: rest) }) || objects.contains(where: { $0.matches(in: rest) })
    }
}
