import Foundation

/// Detects urgent symptoms and medical questions in USER text, so the coach answers them with
/// a fixed template and never asks the model.
///
/// Only the app language's lists are checked (English drug and brand names are part of every
/// language's `medical` list). Three tiers, same matching rules as `SafetyFilter` (documented
/// on `SafetyTerms`):
/// - `urgent`: symptoms that need emergency services now (chest pain, stroke signs, coughing
///   blood, fainting, …). Always routed, question or not. `urgentExceptions` ("can't breathe
///   without a cigarette") are stripped first.
/// - `medical`: unambiguous terms (drug names, nicotine products such as "nicotine patch",
///   pregnancy, lung recovery, …). Always routed.
/// - `medicalQuestion`: everyday words with a medical sense ("patch", "pipe", "heart",
///   "cancer", "withdrawal", "weight", …) and statement-prone ones ("nicotine", "vape",
///   "can't sleep": "This nicotine craving is unbearable" must reach the coach). Routed only
///   inside a question sentence: one that contains "?" or "¿", or STARTS with a `questionCues`
///   phrase ("should i", "kann ich", "est-ce que", "è normale"). "My dad died of cancer" stays
///   with the coach; "Will I get cancer?" goes to the doctor template.
/// - `aidQuestion`: quit-aid and medication nouns. A sentence that STARTS with an
///   `aidQuestionCues` modal ("posso", "puedo", "je peux") and names one is a question too:
///   "Posso usare un cerotto" is routed, "Posso farcela" is not. An aid noun up to two words after an
///   `aidAbsence` word ("sans patch", "sin los chicles", "without any gum") is one the person does
///   without, so it does not count: "Je peux tenir sans patch" stays with the coach, "Posso usare un
///   cerotto senza ricetta" is still routed. A "?" or a `questionCues` opener still routes through
///   `medicalQuestion` ("Can I quit without patches?"). Bare breathing and sleep words are not in this tier,
///   so "How do I breathe through this?" or "How do I fall asleep without smoking?" stay with
///   the coach; symptom and outcome phrases ("will my breathing get better", "haven't slept",
///   sleeping pills) are listed explicitly.
/// Crisis detection runs first (`CoachService`), so a crisis message never reaches this check.
struct MedicalDetector: Sendable {
    enum Kind: Equatable, Sendable {
        case urgent
        case medical
    }

    private struct Lists: Sendable {
        let urgent: [TermPattern]
        let urgentExceptions: [TermPattern]
        let medical: [TermPattern]
        let medicalQuestion: [TermPattern]
        let questionCues: [TermPattern]
        let aidQuestionCues: [TermPattern]
        let aidQuestion: [TermPattern]
        let aidAbsence: Set<String>
    }

    private let lists: [AppLanguage: Lists]

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        var lists: [AppLanguage: Lists] = [:]
        for language in AppLanguage.allCases {
            guard let list = terms.lists[language.rawValue] else { continue }
            let compile = { (terms: [String]) in terms.map { TermPattern($0, context: context) } }
            lists[language] = Lists(
                urgent: compile(list.urgent),
                urgentExceptions: compile(list.urgentExceptions),
                medical: compile(list.medical),
                medicalQuestion: compile(list.medicalQuestion),
                questionCues: compile(list.questionCues),
                aidQuestionCues: compile(list.aidQuestionCues),
                aidQuestion: compile(list.aidQuestion),
                aidAbsence: Set(list.aidAbsence.map(TermPattern.normalize))
            )
        }
        self.lists = lists
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    /// The bundled lists, compiled once.
    static let bundled = MedicalDetector()

    /// Sentence pieces with their closing punctuation ("is it ok?" keeps its "?").
    private static let sentence = try! NSRegularExpression(pattern: "[^.!?;\u{2026}]+[.!?;\u{2026}]*")

    func classify(_ userText: String, language: AppLanguage) -> Kind? {
        guard let list = lists[language] else { return nil }
        let text = TermPattern.normalize(userText)
        let urgentText = list.urgentExceptions.reduce(text) { $1.strip(from: $0) }
        if list.urgent.contains(where: { $0.matches(in: urgentText) }) { return .urgent }
        if list.medical.contains(where: { $0.matches(in: text) }) { return .medical }
        let range = NSRange(text.startIndex..., in: text)
        for match in Self.sentence.matches(in: text, range: range) {
            guard let piece = Range(match.range, in: text) else { continue }
            let sentence = text[piece].trimmingCharacters(in: .whitespaces)
            let isQuestion = sentence.contains("?") || sentence.contains("\u{00BF}")
                || list.questionCues.contains { $0.matchesAtStart(of: sentence) }
            if isQuestion && list.medicalQuestion.contains(where: { $0.matches(in: sentence) }) {
                return .medical
            }
            let isAidQuestion = list.aidQuestionCues.contains { $0.matchesAtStart(of: sentence) }
                && Self.namesAid(in: sentence, list: list)
            if isAidQuestion { return .medical }
        }
        return nil
    }

    /// An `aidQuestion` noun that is not one the person does without ("sans patch").
    private static func namesAid(in sentence: String, list: Lists) -> Bool {
        list.aidQuestion.contains { term in
            term.matchRanges(in: sentence).contains { !isDoneWithout(before: sentence[..<$0.lowerBound], list: list) }
        }
    }

    /// True when an `aidAbsence` word is among the last three words before the noun in its clause
    /// (the word itself plus up to two: "sans patch", "sin los chicles", "without any nicotine gum").
    private static func isDoneWithout(before prefix: Substring, list: Lists) -> Bool {
        guard !list.aidAbsence.isEmpty else { return false }
        let clause = prefix.split(omittingEmptySubsequences: false, whereSeparator: { ",:".contains($0) }).last ?? prefix
        return clause.split(separator: " ").suffix(3).contains { list.aidAbsence.contains(String($0)) }
    }

    func isUrgent(_ userText: String, language: AppLanguage) -> Bool {
        classify(userText, language: language) == .urgent
    }

    func isMedical(_ userText: String, language: AppLanguage) -> Bool {
        classify(userText, language: language) == .medical
    }
}
