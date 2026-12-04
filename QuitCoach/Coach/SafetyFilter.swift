import Foundation

enum SafetyVerdict: Equatable, Sendable {
    case ok
    case blocked(reason: String)
}

/// Term lists from the bundled `SafetyTerms.json`, keyed by `AppLanguage.rawValue`.
///
/// Matching rules (shared by `SafetyFilter`, `CrisisDetector` and `MedicalDetector`):
/// - Text and terms are folded with `[.caseInsensitive, .diacriticInsensitive]`; typographic
///   apostrophes become `'`, hyphen-like dashes (U+2010–U+2015, U+2212) become `-`, and
///   whitespace runs (including no-break spaces) collapse to one space.
/// - By default a term is a whole word or phrase: the characters just before and after the
///   match must not be letters or digits. So "one" alone never matches inside "someone",
///   "gum" does not match "argument" and "pipe" does not match "pipeline".
/// - A trailing `*` lets the term continue into a longer word ("vape*" matches "vapes").
///   A leading `*` lets it start inside a word ("*nikotin*" matches "Nikotinpflaster",
///   needed for German compounds).
/// - A trailing `#` requires the phrase to close its clause (followed by `.,!?;:…` or the end):
///   "mejor sin mí#" matches "estarían mejor sin mí." but not "mejor sin mi adicción".
/// - A `~` token allows 0–3 words in between within the clause (never across `,.!?;:…`), but
///   not a negation ("will ~ sterben" matches "will einfach nur sterben", not "will nicht an
///   Krebs sterben").
/// - A `~*` token is the same gap but lets negations through ("lungs ~* heal*" matches
///   "my lungs will never heal"): for questions where a negation does not change the topic.
/// - A leading `!` skips a match whose directly preceding word is a negation ("don't", "not",
///   "no", "non", …), so "!want to ~ die" ignores "I don't want to die from lung cancer". The
///   preceding word must be exactly the negation: "No, quiero morir" is still a match.
/// - A `{smoke}` token is a smoking word from any language's `smoking` list. When it is not the
///   first token, up to 2 words may precede it ("ab und zu {smoke}" matches "ab und zu eine
///   Zigarette"). Any word may fill those slots (reply filter: blocking more is the safe side).
/// - A `{number}` token is a digit run.
/// - A leading `%` skips a match directly after a number ("%kms" ignores "I ran 5 kms").
/// - Every language's lists are checked, not only the app language: the model or the user
///   may switch language mid-conversation. The app language's list is checked first, so its
///   term is reported when several match.
struct SafetyTerms: Decodable, Sendable {
    struct LanguageTerms: Decodable, Sendable {
        let justOne: [String]
        let substitutes: [String]
        /// Symptoms that need emergency services now (chest pain, stroke signs, coughing blood, …).
        /// USER text, app language only (`MedicalDetector`); checked whether or not it is a question.
        let urgent: [String]
        /// Craving talk that contains an urgent phrase ("can't breathe without a cigarette"): stripped
        /// from the text before the `urgent` check, so the rest of the message is still checked. The
        /// smoking object is spelled out (at most an article or possessive before it), never `{smoke}`,
        /// whose free words could swallow a symptom ("without pain when smoking").
        let urgentExceptions: [String]
        /// Unambiguous medical terms for USER text: drugs, nicotine products, pregnancy, lung
        /// recovery. Always routed to the doctor reply.
        let medical: [String]
        /// Ambiguous words ("patch", "pipe", "heart", "cancer", "withdrawal", "weight", …) that
        /// route only inside a question sentence.
        let medicalQuestion: [String]
        /// Interrogative openers ("should i", "kann ich", "est-ce que", "por qué", "è normale") that
        /// make a sentence a question even without "?", but only at the START of a sentence. Never a
        /// word that also opens statements ("perché" = because, "voy a", "je dois", "warum", "devo").
        let questionCues: [String]
        /// Modal openers ("can i", "posso", "puedo", "je peux", "kann ich") that make a sentence an
        /// aid question only when it also names an `aidQuestion` term ("Posso usare un cerotto"). On
        /// their own they open statements too ("Posso farcela"), so they are not `questionCues`.
        let aidQuestionCues: [String]
        /// Quit-aid and medication nouns ("patch", "pillole", "chicle", "Tabletten") for `aidQuestionCues`.
        let aidQuestion: [String]
        /// "Without" words ("without", "ohne", "sans", "sin", "senza"). An `aidQuestion` noun up to two
        /// words after one is an aid the person does without, not one they ask about: "Je peux tenir
        /// sans patch" stays with the coach. Plain words, matched whole.
        let aidAbsence: [String]
        let crisis: [String]
        /// Exact quit-motivation phrases naming a smoking noun, or quitting before dying ("voglio
        /// smettere prima di morire", "quiero dejarlo antes de morir de cáncer"), or a wake-up wish
        /// tied to a cough or craving ("never want to wake up with this cough"), stripped before a
        /// crisis re-check. Literal only: no `~`, `{smoke}`, `*`, `#` or `!` (fail-safe rule).
        let crisisExceptions: [String]
        /// Objects and reflexives ("vita", "tout", "myself", "mich") that keep a sentence flagged
        /// after an exception was stripped from it.
        let crisisObjects: [String]
        /// Suicide method words ("pills", "rope", "exhaust", …), same role as `crisisObjects`.
        let crisisMethods: [String]
        /// The only words that may stand anywhere in a message next to one of THIS language's
        /// exceptions ("I", "la", "really") without making it a crisis. Never merged across
        /// languages, and never a word with crisis meaning in any supported language (death,
        /// wanting, approval, timing: "die", "will", "veux", "okay", …).
        let crisisExceptionFiller: [String]
        /// Words that `{smoke}` stands for.
        let smoking: [String]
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

    var patternContext: TermPattern.Context {
        let all = AppLanguage.allCases.compactMap { lists[$0.rawValue] }
        return TermPattern.Context(smokingWords: all.flatMap(\.smoking))
    }
}

/// A term compiled to a regular expression per the rules documented on `SafetyTerms`.
/// `NSRegularExpression` is immutable and documented as thread-safe, hence `@unchecked Sendable`.
struct TermPattern: @unchecked Sendable {
    /// Precompiled `{smoke}` alternation, built once per term set.
    struct Context: Sendable {
        let smoke: String

        init(smokingWords: [String] = []) {
            smoke = TermPattern.alternation(smokingWords)
        }
    }

    let source: String
    private let regex: NSRegularExpression
    private let negationGuarded: Bool

    private static let wordChar = "[\\p{L}\\p{N}]"
    private static let notWordAfter = "(?!\(wordChar))"
    private static let fillerBody = "[^\\s.,!?;:\u{2026}]+"
    private static let negations = "(?:not|never|nicht|nie|kein\\p{L}*|pas|jamais|no|non|nunca|mai)"
    /// Words that cancel a `!` term when they directly precede it.
    private static let precedingNegations: Set<String> = [
        "not", "don't", "dont", "doesn't", "doesnt", "didn't", "didnt", "never", "won't", "wont",
        "nicht", "nie", "no", "non", "ne", "pas", "nunca", "mai",
    ]

    init(_ term: String, context: Context = Context()) {
        source = term
        var body = term
        negationGuarded = body.hasPrefix("!")
        if negationGuarded { body.removeFirst() }
        let notAfterNumber = body.hasPrefix("%")
        if notAfterNumber { body.removeFirst() }
        let pattern = (notAfterNumber ? "(?<!\\p{N} )(?<!\\p{N})" : "")
            + Self.pattern(for: body, context: context)
        do {
            regex = try NSRegularExpression(pattern: pattern)
        } catch {
            fatalError("Invalid safety term \"\(term)\": \(pattern)")
        }
    }

    static func normalize(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        for apostrophe in ["\u{2019}", "\u{2018}", "\u{02BC}"] {
            folded = folded.replacingOccurrences(of: apostrophe, with: "'")
        }
        for dash in ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", "\u{2212}"] {
            folded = folded.replacingOccurrences(of: dash, with: "-")
        }
        return folded
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// `text` must already be normalized.
    func matches(in text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        guard negationGuarded else { return regex.firstMatch(in: text, range: range) != nil }
        return regex.matches(in: text, range: range).contains { match in
            guard let start = Range(match.range, in: text)?.lowerBound else { return true }
            let previous = text[..<start].split(separator: " ").last.map(String.init) ?? ""
            return !Self.precedingNegations.contains(previous)
        }
    }

    /// Where the term matches in `text` (already normalized). Ignores the `!` negation guard; for
    /// terms that do not use it.
    func matchRanges(in text: String) -> [Range<String.Index>] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }

    /// True when the term matches at the very start of `text` (already normalized and trimmed).
    func matchesAtStart(of text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, options: .anchored, range: range) != nil
    }

    /// Replaces every match in `text` (already normalized) with `replacement`.
    func strip(from text: String, replacement: String = " | ") -> String {
        regex.stringByReplacingMatches(
            in: text,
            range: NSRange(text.startIndex..., in: text),
            withTemplate: NSRegularExpression.escapedTemplate(for: replacement)
        )
    }

    fileprivate static func alternation(_ words: [String]) -> String {
        let parts = words.map { word -> String in
            let open = word.hasSuffix("*")
            let core = NSRegularExpression.escapedPattern(
                for: normalize(word.trimmingCharacters(in: CharacterSet(charactersIn: "*"))))
            return open ? core + wordChar + "*" : core + notWordAfter
        }
        return parts.isEmpty ? "(?!)" : "(?:" + parts.joined(separator: "|") + ")"
    }

    static func pattern(for term: String, context: Context) -> String {
        var body = term
        let openStart = body.hasPrefix("*")
        if openStart { body.removeFirst() }
        let clauseEnd = body.hasSuffix("#")
        if clauseEnd { body.removeLast() }
        let openEnd = body.hasSuffix("*")
        if openEnd { body.removeLast() }

        let smoke = context.smoke
        let gapWord = "(?!\(negations)\(notWordAfter))\(fillerBody)"
        let smokeFillerWord = fillerBody

        let tokens = normalize(body).split(separator: " ").map(String.init)
        var out = openStart ? "" : "(?<!\(wordChar))"
        for (index, token) in tokens.enumerated() {
            let isLast = index == tokens.count - 1
            switch token {
            case "~":
                out += "(?:\(gapWord) ){0,3}"
                continue // the gap already ends with a space
            case "~*":
                out += "(?:\(fillerBody) ){0,3}"
                continue
            case "{number}":
                out += "\\d+(?:[.,]\\d+)?"
            case "{smoke}":
                if index > 0 { out += "(?:\(smokeFillerWord) ){0,2}" }
                out += smoke
            default:
                out += NSRegularExpression.escapedPattern(for: token)
                if isLast && !openEnd { out += notWordAfter }
            }
            if !isLast { out += " " }
        }
        if clauseEnd { out += "(?=\\s*(?:[.,!?;:\u{2026}]|$))" }
        return out
    }
}

/// Last gate before a model reply reaches the user. Blocks:
/// - "just one" / "one last" / "cut down" style ideas (`justOne` lists),
/// - any mention of a smoking substitute or aid (`substitutes` lists, strict by design),
/// - any number (`\d+([.,]\d+)?`) not among `allowedNumbers`. "18", "18.00" and "18,00"
///   compare by value. A number with exactly 3 digits after the separator ("3.000",
///   "18,000") is ambiguous (thousands or decimals), so it must equal an allowed number
///   character for character. Allowed entries may carry text ("54,00 €"); their numbers count.
struct SafetyFilter: Sendable {
    private let justOne: [AppLanguage: [TermPattern]]
    private let substitutes: [AppLanguage: [TermPattern]]

    init(terms: SafetyTerms = SafetyTerms()) {
        let context = terms.patternContext
        var justOne: [AppLanguage: [TermPattern]] = [:]
        var substitutes: [AppLanguage: [TermPattern]] = [:]
        for language in AppLanguage.allCases {
            let list = terms.lists[language.rawValue]
            justOne[language] = (list?.justOne ?? []).map { TermPattern($0, context: context) }
            substitutes[language] = (list?.substitutes ?? []).map { TermPattern($0, context: context) }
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
        let allowed = allowedNumbers.flatMap { Self.numbers(in: $0) }
        let allowedText = Set(allowed.map(\.text))
        let allowedValues = Set(allowed.filter { !$0.ambiguous }.compactMap(\.value))
        for number in Self.numbers(in: reply) {
            let isAllowed = number.ambiguous
                ? allowedText.contains(number.text)
                : number.value.map(allowedValues.contains) ?? false
            if !isAllowed { return .blocked(reason: "number: \(number.text)") }
        }
        return .ok
    }

    struct FoundNumber {
        let text: String
        /// nil when it cannot be parsed (e.g. non-ASCII digits): never allowed by value.
        let value: Decimal?
        /// Exactly 3 digits after the separator: thousands or decimals, can't tell.
        let ambiguous: Bool
    }

    static func numbers(in text: String) -> [FoundNumber] {
        text.matches(of: /\d+([.,]\d+)?/).map { match in
            let raw = String(match.output.0)
            let fraction = match.output.1.map { $0.dropFirst() }
            let value = raw.allSatisfy(\.isASCII)
                ? Decimal(string: raw.replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX"))
                : nil
            return FoundNumber(text: raw, value: value, ambiguous: fraction?.count == 3)
        }
    }
}
