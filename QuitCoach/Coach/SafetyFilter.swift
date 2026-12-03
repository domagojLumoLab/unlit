import Foundation

enum SafetyVerdict: Equatable, Sendable {
    case ok
    case blocked(reason: String)
}

/// Term lists from the bundled `SafetyTerms.json`, keyed by `AppLanguage.rawValue`.
///
/// Matching rules (shared by `SafetyFilter` and `CrisisDetector`):
/// - Text and terms are folded with `[.caseInsensitive, .diacriticInsensitive]`, typographic
///   apostrophes become `'`, and whitespace runs collapse to one space.
/// - By default a term is a whole word or phrase: the characters just before and after the
///   match must not be letters or digits. So "one" alone never matches inside "someone",
///   and "gum" does not match "argument".
/// - A trailing `*` lets the term continue into a longer word ("vape*" matches "vapes").
///   A leading `*` lets it start inside a word ("*nikotin*" matches "Nikotinpflaster",
///   needed for German compounds).
/// - Every language's lists are checked, not only the app language: the model or the user
///   may switch language mid-conversation. The app language's list is checked first, so its
///   term is reported when several match.
/// - `crisisExceptions` phrases are removed from user text before crisis matching, for the
///   few quit-smoking idioms that contain a crisis phrase ("farla finita con le sigarette").
struct SafetyTerms: Decodable, Sendable {
    struct LanguageTerms: Decodable, Sendable {
        let justOne: [String]
        let substitutes: [String]
        let crisis: [String]
        let crisisExceptions: [String]
    }

    let lists: [String: LanguageTerms]

    init(lists: [String: LanguageTerms]) {
        self.lists = lists
    }

    /// The JSON ships with the app, so a load failure is a build defect.
    init(bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "SafetyTerms", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lists = try? JSONDecoder().decode([String: LanguageTerms].self, from: data) else {
            fatalError("Missing or invalid bundled content: SafetyTerms.json")
        }
        self.lists = lists
    }

    /// The app language first, then every other language.
    func ordered(from language: AppLanguage) -> [LanguageTerms] {
        let order = [language] + AppLanguage.allCases.filter { $0 != language }
        return order.compactMap { lists[$0.rawValue] }
    }
}

/// A term compiled per the rules documented on `SafetyTerms`.
struct TermPattern: Sendable {
    let source: String
    private let core: String
    private let openStart: Bool
    private let openEnd: Bool

    init(_ term: String) {
        source = term
        openStart = term.hasPrefix("*")
        openEnd = term.hasSuffix("*")
        core = TermPattern.normalize(term.trimmingCharacters(in: CharacterSet(charactersIn: "*")))
    }

    static func normalize(_ text: String) -> String {
        let folded = text
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{02BC}", with: "'")
        return folded
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// `text` must already be normalized.
    func matches(in text: String) -> Bool {
        guard !core.isEmpty else { return false }
        var searchStart = text.startIndex
        while let range = text.range(of: core, range: searchStart..<text.endIndex) {
            let startOK = openStart || range.lowerBound == text.startIndex
                || !Self.isWordCharacter(text[text.index(before: range.lowerBound)])
            let endOK = openEnd || range.upperBound == text.endIndex
                || !Self.isWordCharacter(text[range.upperBound])
            if startOK && endOK { return true }
            searchStart = text.index(after: range.lowerBound)
        }
        return false
    }

    private static func isWordCharacter(_ c: Character) -> Bool {
        c.isLetter || c.isNumber
    }
}

/// Last gate before a model reply reaches the user. Blocks:
/// - "just one" / "cut down" style ideas (`justOne` lists),
/// - any mention of a smoking substitute or aid (`substitutes` lists, strict by design),
/// - any number (`\d+([.,]\d+)?`) whose value is not among `allowedNumbers`; "18", "18.00" and
///   "18,00" compare equal. Allowed entries may carry text ("54,00 €"); their numbers count.
struct SafetyFilter: Sendable {
    private let justOne: [AppLanguage: [TermPattern]]
    private let substitutes: [AppLanguage: [TermPattern]]

    init(terms: SafetyTerms = SafetyTerms()) {
        var justOne: [AppLanguage: [TermPattern]] = [:]
        var substitutes: [AppLanguage: [TermPattern]] = [:]
        for language in AppLanguage.allCases {
            let list = terms.lists[language.rawValue]
            justOne[language] = (list?.justOne ?? []).map(TermPattern.init)
            substitutes[language] = (list?.substitutes ?? []).map(TermPattern.init)
        }
        self.justOne = justOne
        self.substitutes = substitutes
    }

    init(bundle: Bundle) {
        self.init(terms: SafetyTerms(bundle: bundle))
    }

    func check(reply: String, language: AppLanguage, allowedNumbers: Set<String>) -> SafetyVerdict {
        let text = TermPattern.normalize(reply)
        let order = [language] + AppLanguage.allCases.filter { $0 != language }
        for lang in order {
            if let hit = justOne[lang]?.first(where: { $0.matches(in: text) }) {
                return .blocked(reason: "justOne(\(lang.rawValue)): \(hit.source)")
            }
        }
        for lang in order {
            if let hit = substitutes[lang]?.first(where: { $0.matches(in: text) }) {
                return .blocked(reason: "substitute(\(lang.rawValue)): \(hit.source)")
            }
        }
        let allowed = Set(allowedNumbers.flatMap { Self.numbers(in: $0).compactMap(\.value) })
        for number in Self.numbers(in: reply) {
            guard let value = number.value, allowed.contains(value) else {
                return .blocked(reason: "number: \(number.text)")
            }
        }
        return .ok
    }

    /// Every `\d+([.,]\d+)?` run, with its numeric value (nil when it cannot be parsed,
    /// e.g. non-ASCII digits, which therefore never count as allowed).
    static func numbers(in text: String) -> [(text: String, value: Decimal?)] {
        text.matches(of: /\d+([.,]\d+)?/).map { match in
            let raw = String(match.output.0)
            let ascii = raw.allSatisfy { $0.isASCII }
            let value = ascii
                ? Decimal(string: raw.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX"))
                : nil
            return (raw, value)
        }
    }
}
