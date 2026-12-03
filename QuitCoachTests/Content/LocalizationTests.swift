import Testing
import Foundation

/// Checks the string catalogs: every key translated into de, fr, es and it (plural variants
/// included), and the catalog in step with the keys the code uses.
struct LocalizationTests {
    private final class BundleAnchor {}

    static let translatedLanguages = ["de", "fr", "es", "it"]
    static let allLanguages = ["en"] + translatedLanguages

    // MARK: - Loading

    /// The raw `.xcstrings` JSON, copied into the test bundle (the app bundle only holds the compiled
    /// `.strings` files).
    private static func loadCatalog(_ name: String) throws -> [String: Any] {
        let url = try #require(Bundle(for: BundleAnchor.self).url(forResource: name, withExtension: "xcstrings"),
                               "\(name).xcstrings is not in the test bundle")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        return try #require(object as? [String: Any])
    }

    private static func strings(of catalog: [String: Any]) -> [String: [String: Any]] {
        (catalog["strings"] as? [String: [String: Any]]) ?? [:]
    }

    private static func localization(_ entry: [String: Any], _ language: String) -> [String: Any]? {
        (entry["localizations"] as? [String: [String: Any]])?[language]
    }

    /// Every `stringUnit` below a localization (a plain string, or each plural / device variant).
    private static func units(in node: Any) -> [[String: Any]] {
        guard let dict = node as? [String: Any] else { return [] }
        var found: [[String: Any]] = []
        if let unit = dict["stringUnit"] as? [String: Any] { found.append(unit) }
        for (key, value) in dict where key != "stringUnit" { found += units(in: value) }
        return found
    }

    private static func pluralCases(_ localization: [String: Any]) -> [String: Any]? {
        (localization["variations"] as? [String: Any])?["plural"] as? [String: Any]
    }

    // MARK: - Translation state

    @Test func catalog_isNotEmpty() throws {
        let strings = Self.strings(of: try Self.loadCatalog("Localizable"))
        #expect(strings.count >= 50)
    }

    @Test func everyKey_translatedInAllFiveLanguages() throws {
        let strings = Self.strings(of: try Self.loadCatalog("Localizable"))
        #expect(!strings.isEmpty)
        for (key, entry) in strings.sorted(by: { $0.key < $1.key }) {
            if entry["shouldTranslate"] as? Bool == false { continue }
            for language in Self.translatedLanguages {
                guard let loc = Self.localization(entry, language) else {
                    Issue.record("\"\(key)\" has no \(language) entry")
                    continue
                }
                let units = Self.units(in: loc)
                #expect(!units.isEmpty, "\"\(key)\" \(language) has no string unit")
                for unit in units {
                    #expect(unit["state"] as? String == "translated", "\"\(key)\" \(language) is not translated")
                    #expect(!((unit["value"] as? String) ?? "").isEmpty, "\"\(key)\" \(language) is empty")
                }
                if let plural = Self.pluralCases(loc) {
                    #expect(plural["one"] != nil && plural["other"] != nil, "\"\(key)\" \(language) lacks one/other")
                }
            }
        }
    }

    @Test func englishPluralKeys_arePluralInEveryLanguage() throws {
        let strings = Self.strings(of: try Self.loadCatalog("Localizable"))
        for (key, entry) in strings {
            guard let en = Self.localization(entry, "en"), Self.pluralCases(en) != nil else { continue }
            for language in Self.translatedLanguages {
                let loc = Self.localization(entry, language)
                #expect(loc.flatMap(Self.pluralCases) != nil, "\"\(key)\" \(language) lost its plural variants")
            }
        }
    }

    @Test func specifiers_matchTheSourceInEveryLanguage() throws {
        let strings = Self.strings(of: try Self.loadCatalog("Localizable"))
        for (key, entry) in strings {
            let expected = Self.specifiers(key)
            for language in Self.translatedLanguages {
                guard let loc = Self.localization(entry, language) else { continue }
                for unit in Self.units(in: loc) {
                    let value = (unit["value"] as? String) ?? ""
                    // A plural variant may drop the count ("one" -> "a day"), never add or change one.
                    let got = Self.specifiers(value)
                    #expect(Set(got).isSubset(of: Set(expected)), "\"\(key)\" \(language): \(value)")
                    if Self.pluralCases(loc) == nil {
                        #expect(got.sorted() == expected.sorted(), "\"\(key)\" \(language): \(value)")
                    }
                }
            }
        }
    }

    @Test func translations_keepTheBrandAndAvoidForbiddenPhrases() throws {
        let strings = Self.strings(of: try Self.loadCatalog("Localizable"))
        let banned = ["nicotine", "nikotin", "nicotina", "nicotinique", "just one", "nur eine", "juste une", "solo una", "solo uno", "solo un", "solo una"]
        for (key, entry) in strings {
            for language in Self.allLanguages {
                guard let loc = Self.localization(entry, language) else { continue }
                for unit in Self.units(in: loc) {
                    let value = ((unit["value"] as? String) ?? "").lowercased()
                    for word in banned {
                        #expect(!value.contains(word), "\"\(key)\" \(language) contains \(word)")
                    }
                }
            }
        }
    }

    // MARK: - InfoPlist

    @Test func displayName_isUnlitInEveryLanguage() throws {
        let strings = Self.strings(of: try Self.loadCatalog("InfoPlist"))
        let entry = try #require(strings["CFBundleDisplayName"])
        for language in Self.allLanguages {
            let loc = try #require(Self.localization(entry, language), "no \(language)")
            let unit = try #require(Self.units(in: loc).first)
            #expect(unit["value"] as? String == "Unlit")
            #expect(unit["state"] as? String == "translated")
        }
    }

    @Test func infoPlist_everyKeyTranslated() throws {
        let strings = Self.strings(of: try Self.loadCatalog("InfoPlist"))
        for (key, entry) in strings {
            for language in Self.allLanguages {
                let units = Self.localization(entry, language).map(Self.units(in:)) ?? []
                #expect(!units.isEmpty && units.allSatisfy { $0["state"] as? String == "translated" }, "\(key) \(language)")
            }
        }
    }

    // MARK: - Catalog versus code

    @Test func keysUsedInCode_matchTheCatalog() throws {
        let catalogKeys = Set(Self.strings(of: try Self.loadCatalog("Localizable")).keys.map(Self.normalized))
        let used = try Self.keysUsedInSources()
        #expect(used.count >= 50, "found only \(used.count) keys in the sources")
        let missing = used.subtracting(catalogKeys)
        #expect(missing.isEmpty, "keys in code but not in the catalog: \(missing.sorted())")
        let unused = catalogKeys.subtracting(used)
        #expect(unused.isEmpty, "keys in the catalog but not in code: \(unused.sorted())")
    }

    @Test func appBundle_declaresTheFiveLanguages() {
        let localizations = Set(Bundle.main.localizations.filter { $0 != "Base" })
        #expect(localizations == Set(Self.allLanguages))
        #expect(Bundle.main.developmentLocalization == "en")
    }

    // MARK: - Helpers

    private static var specifierPattern: Regex<Substring> { #/%(?:\d+\$)?(?:l{1,2})?[@dfsuxXi]/# }

    /// The format specifiers of a string, position numbers dropped and `%lld`/`%d` treated alike.
    static func specifiers(_ text: String) -> [String] {
        text.matches(of: specifierPattern).map { match in
            let raw = String(match.output)
            let type = raw.last!
            return (type == "d" || type == "i" || type == "u") ? "int" : String(type)
        }
    }

    /// A key with every format specifier replaced by one marker, so `%lld` and `\(count)` compare equal.
    static func normalized(_ key: String) -> String {
        key.replacing(specifierPattern, with: "\u{1}").replacingOccurrences(of: "%%", with: "%")
    }

    private static let sourceRoot = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "QuitCoach")

    /// Initializers whose first literal argument SwiftUI looks up as a localization key.
    private static let literalCallers = [
        "String(localized: ", "Text(", "Button(", "Label(", "Section(", "Toggle(", "Picker(", "DatePicker(",
        "Stepper(", "Link(", "LabeledContent(", "NavigationLink(", "TextField(", ".navigationTitle(",
        ".accessibilityLabel(", ".accessibilityHint(", ".accessibilityValue(", "ProgressView(", "Menu(",
    ]

    /// Every localized string literal in the app sources, interpolations as one marker.
    static func keysUsedInSources() throws -> Set<String> {
        let files = try #require(FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil))
        var keys = Set<String>()
        for case let url as URL in files where url.pathExtension == "swift" {
            let source = try String(contentsOf: url, encoding: .utf8)
            // Debug-only screens are developer tools and not localized.
            if source.hasPrefix("#if DEBUG") { continue }
            for caller in literalCallers {
                var search = source.startIndex
                while let range = source.range(of: caller, range: search..<source.endIndex) {
                    search = range.upperBound
                    // `Text(verbatim:)`, `Text(someVar)` and friends have no literal first argument.
                    let rest = source[range.upperBound...]
                    guard rest.first == "\"" else {
                        keys.formUnion(ternaryLiterals(in: rest))
                        continue
                    }
                    // Skip a caller that is the tail of a longer identifier (`SomeText(`).
                    if !caller.hasPrefix("."), caller != "String(localized: ", range.lowerBound > source.startIndex {
                        let before = source[source.index(before: range.lowerBound)]
                        if before.isLetter || before.isNumber || before == "_" { continue }
                    }
                    if let literal = parseLiteral(rest) { keys.insert(literal) }
                }
            }
        }
        return keys
    }

    /// `Text(flag ? "a" : "b")`: both literals of a conditional that is the whole first argument.
    private static func ternaryLiterals(in text: Substring) -> [String] {
        var depth = 1
        var end = text.startIndex
        while end < text.endIndex, depth > 0 {
            if text[end] == "(" { depth += 1 }
            if text[end] == ")" { depth -= 1 }
            end = text.index(after: end)
        }
        let args = text[..<end]
        guard let question = args.range(of: " ? \"") else { return [] }
        let first = args[args.index(before: question.upperBound)...]
        guard let a = parseLiteral(first) else { return [] }
        guard let colon = args.range(of: " : \"", range: question.upperBound..<args.endIndex) else { return [a] }
        let second = args[args.index(before: colon.upperBound)...]
        return [a] + (parseLiteral(second).map { [$0] } ?? [])
    }

    /// Reads a `"..."` literal; every `\(...)` interpolation (parentheses balanced) becomes one marker.
    private static func parseLiteral(_ text: Substring) -> String? {
        var result = ""
        var i = text.index(after: text.startIndex)
        while i < text.endIndex {
            let c = text[i]
            if c == "\"" { return result }
            if c == "\\" {
                let next = text.index(after: i)
                guard next < text.endIndex else { return nil }
                if text[next] == "(" {
                    var depth = 0
                    var j = next
                    while j < text.endIndex {
                        if text[j] == "(" { depth += 1 }
                        if text[j] == ")" { depth -= 1; if depth == 0 { break } }
                        j = text.index(after: j)
                    }
                    guard j < text.endIndex else { return nil }
                    result += "\u{1}"
                    i = text.index(after: j)
                    continue
                }
                switch text[next] {
                case "n": result += "\n"
                case "t": result += "\t"
                default: result.append(text[next])
                }
                i = text.index(after: next)
                continue
            }
            result.append(c)
            i = text.index(after: i)
        }
        return nil
    }
}
