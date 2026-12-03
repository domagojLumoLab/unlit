import Foundation

enum FallbackKind: String, CaseIterable, Sendable {
    case morning, craving, eveningGood, eveningSlip, crisis, medical
}

struct RecoveryFact: Decodable, Equatable, Sendable {
    let id: String
    let afterHours: Double
    let text: [String: String]
    let source: String

    func text(in language: AppLanguage) -> String {
        text[language.rawValue] ?? text[AppLanguage.en.rawValue] ?? ""
    }
}

struct CrisisLine: Decodable, Equatable, Sendable {
    let name: String
    let phone: String
    let url: URL
}

/// Static, bundled content. The JSON files ship with the app, so a load failure is a build defect.
struct ContentCatalog: Sendable {
    let facts: [RecoveryFact]
    private let fallbacks: [String: [String: [String]]]
    private let defaultCrisisLine: CrisisLine
    private let crisisLines: [String: CrisisLine]

    private struct CrisisFile: Decodable {
        let `default`: CrisisLine
        let regions: [String: CrisisLine]
    }

    init(bundle: Bundle = .main) {
        func load<T: Decodable>(_ name: String, as type: T.Type) -> T {
            guard let url = bundle.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let value = try? JSONDecoder().decode(T.self, from: data) else {
                fatalError("Missing or invalid bundled content: \(name).json")
            }
            return value
        }
        facts = load("RecoveryFacts", as: [RecoveryFact].self).sorted { $0.afterHours < $1.afterHours }
        fallbacks = load("FallbackReplies", as: [String: [String: [String]]].self)
        let crisis = load("CrisisLines", as: CrisisFile.self)
        defaultCrisisLine = crisis.default
        crisisLines = crisis.regions
    }

    /// The last fact whose milestone has been reached.
    func fact(forHours hours: Double, language: AppLanguage) -> RecoveryFact? {
        facts.last { $0.afterHours <= hours }
    }

    /// The first fact whose milestone has not yet been reached.
    func nextFact(afterHours hours: Double) -> RecoveryFact? {
        facts.first { $0.afterHours > hours }
    }

    func fallbackCount(_ kind: FallbackKind, language: AppLanguage) -> Int {
        variants(kind, language).count
    }

    func fallback(_ kind: FallbackKind, language: AppLanguage, index: Int) -> String {
        let list = variants(kind, language)
        guard !list.isEmpty else { return "" }
        let wrapped = ((index % list.count) + list.count) % list.count
        return list[wrapped]
    }

    func crisisLine(regionCode: String?) -> CrisisLine {
        guard let code = regionCode?.uppercased(), let line = crisisLines[code] else {
            return defaultCrisisLine
        }
        return line
    }

    /// The language's own variants, with no English fallback; nil when the entry is missing.
    func rawFallbackVariants(kind: FallbackKind, language: AppLanguage) -> [String]? {
        Self.rawVariants(in: fallbacks, kind: kind, language: language)
    }

    static func rawVariants(in table: [String: [String: [String]]], kind: FallbackKind, language: AppLanguage) -> [String]? {
        table[kind.rawValue]?[language.rawValue]
    }

    /// Runtime lookup; falls back to English for resilience.
    private func variants(_ kind: FallbackKind, _ language: AppLanguage) -> [String] {
        rawFallbackVariants(kind: kind, language: language)
            ?? rawFallbackVariants(kind: kind, language: .en)
            ?? []
    }
}
