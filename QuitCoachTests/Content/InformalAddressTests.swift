import Testing
import Foundation

/// The app speaks informally in every language (du / tu / tú / tu). Scans the translated content files
/// and the string catalog for the formal markers so a formal text cannot come back.
struct InformalAddressTests {
    private final class BundleAnchor {}

    /// Formal-address markers found in `text`. Capitalised German "Sie" / "Ihr…" and Italian "Lei" count only
    /// in the middle of a sentence, where a capital can only mean the formal form.
    static func formalMarkers(in text: String, language: String) -> [String] {
        switch language {
        case "fr":
            return matches(#"\b(vous|votre|vos)\b"#, in: text, options: .caseInsensitive)
        case "es":
            return matches(#"\busted(es)?\b"#, in: text, options: .caseInsensitive)
        case "de":
            return midSentence(#"\b(Sie|Ihnen|Ihr\w*)\b"#, in: text)
        case "it":
            return midSentence(#"\bLei\b"#, in: text)
        default:
            return []
        }
    }

    private static func matches(_ pattern: String, in text: String, options: NSRegularExpression.Options = []) -> [String] {
        let regex = try! NSRegularExpression(pattern: pattern, options: options)
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }
    }

    private static func midSentence(_ pattern: String, in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            var i = match.range.location - 1
            while i >= 0, ns.character(at: i) == 0x20 || ns.character(at: i) == 0xA0 { i -= 1 }
            guard i >= 0 else { return nil }                       // start of the text
            let previous = Character(UnicodeScalar(ns.character(at: i))!)
            if ".!?:…\"«»„“¡¿".contains(previous) { return nil }    // start of a sentence or a quote
            return ns.substring(with: match.range)
        }
    }

    @Test func detector_flagsFormalAndLeavesInformal() {
        #expect(Self.formalMarkers(in: "Rappelez-vous pourquoi vous avez commencé", language: "fr").count == 2)
        #expect(Self.formalMarkers(in: "Votre corps. Vos poumons", language: "fr").count == 2)
        #expect(Self.formalMarkers(in: "Rappelle-toi pourquoi tu as commencé", language: "fr").isEmpty)
        #expect(Self.formalMarkers(in: "Wie geht es Ihnen? Haben Sie Ihr Ziel im Blick", language: "de").count == 3)
        #expect(Self.formalMarkers(in: "Dein Körper dankt dir. Sie sagen, es wird leichter. Weil sie es wissen", language: "de").isEmpty)
        #expect(Self.formalMarkers(in: "Si usted quiere", language: "es") == ["usted"])
        #expect(Self.formalMarkers(in: "Se Lei vuole. Lei è qui", language: "it") == ["Lei"])
        #expect(Self.formalMarkers(in: "Se tu vuoi. Lei è qui. Ma lei sa", language: "it").isEmpty)
    }

    private func jsonStrings(_ name: String, language: String) throws -> [String] {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "json"))
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
        switch object {
        case let table as [String: [String: [String]]]:
            return table.values.flatMap { $0[language] ?? [] }
        case let facts as [[String: Any]]:
            return facts.compactMap { ($0["text"] as? [String: String])?[language] }
        default:
            Issue.record("unexpected shape of \(name).json")
            return []
        }
    }

    @Test(arguments: ["de", "fr", "es", "it"])
    func contentFiles_useInformalAddress(language: String) throws {
        for file in ["FallbackReplies", "RecoveryFacts"] {
            let texts = try jsonStrings(file, language: language)
            #expect(!texts.isEmpty, "\(file) \(language)")
            for text in texts {
                let found = Self.formalMarkers(in: text, language: language)
                #expect(found.isEmpty, "\(file) \(language) formal \(found): \(text)")
            }
        }
    }

    @Test(arguments: ["de", "fr", "es", "it"])
    func uiCatalog_usesInformalAddress(language: String) throws {
        let url = try #require(Bundle(for: BundleAnchor.self).url(forResource: "Localizable", withExtension: "xcstrings"))
        let root = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        func values(_ node: Any) -> [String] {
            guard let dict = node as? [String: Any] else { return [] }
            var out: [String] = []
            if let unit = dict["stringUnit"] as? [String: Any], let v = unit["value"] as? String { out.append(v) }
            for (k, v) in dict where k != "stringUnit" { out += values(v) }
            return out
        }
        for (key, entry) in strings {
            guard let loc = (entry["localizations"] as? [String: Any])?[language] else { continue }
            for value in values(loc) {
                #expect(Self.formalMarkers(in: value, language: language).isEmpty, "\(key) \(language): \(value)")
            }
        }
    }
}
