import Foundation

enum FallbackKind: String, CaseIterable, Sendable {
    case morning, craving, eveningGood, eveningSlip, crisis, medical
    /// Urgent symptoms: call the emergency number (`{phone}`) now.
    case urgentSymptom
    /// Before the quit date: "your quit day is in {days}" (`countdown`), or on the day itself.
    case countdown, countdownToday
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

/// The general emergency number (ambulance), not a crisis or suicide line.
struct EmergencyLine: Equatable, Sendable {
    let name: String
    let phone: String
}

/// Static, bundled content. The JSON files ship with the app, so a load failure is a build defect.
struct ContentCatalog: Sendable {
    let facts: [RecoveryFact]
    private let fallbacks: [String: [String: [String]]]
    private let defaultCrisisLine: DefaultCrisisLine
    private let crisisLines: [String: RegionalCrisisLine]
    private let emergency: EmergencyNumbers
    private let tips: DailyTipsFile

    /// The line for a region without its own: one number, named in each language.
    private struct DefaultCrisisLine: Decodable {
        let names: [String: String]
        let phone: String
        let url: URL
    }

    /// A regional line: its primary name, plus the official names it has in other app languages.
    private struct RegionalCrisisLine: Decodable {
        let name: String
        let names: [String: String]?
        let phone: String
        let url: URL
    }

    /// Emergency numbers by region (112 in the EU, 911 in North America, 999 in the UK).
    private struct EmergencyNumbers: Decodable {
        let names: [String: String]
        let `default`: String
        let regions: [String: String]
    }

    /// `DailyTips.json`: per-trigger tips and general challenges, each in every app language.
    private struct DailyTipsFile: Decodable {
        struct Challenge: Decodable {
            /// Fits before the quit date too (no "since you quit", no money saved).
            let beforeQuit: Bool
            let text: [String: String]
        }
        let triggers: [String: [[String: String]]]
        let challenges: [Challenge]
    }

    private struct CrisisFile: Decodable {
        let `default`: DefaultCrisisLine
        let regions: [String: RegionalCrisisLine]
        let emergency: EmergencyNumbers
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
        emergency = crisis.emergency
        tips = load("DailyTips", as: DailyTipsFile.self)
    }

    /// The last fact whose milestone has been reached.
    func fact(forHours hours: Double, language: AppLanguage) -> RecoveryFact? {
        facts.last { $0.afterHours <= hours }
    }

    /// The newest fact reached by `hours`, but only if it was reached after `earlier`: a fact is news once,
    /// not every day until the next one (the facts are weeks or months apart).
    func fact(forHours hours: Double, reachedAfter earlier: Double) -> RecoveryFact? {
        guard let fact = facts.last(where: { $0.afterHours <= hours }), fact.afterHours > earlier else { return nil }
        return fact
    }

    /// The first fact whose milestone has not yet been reached.
    func nextFact(afterHours hours: Double) -> RecoveryFact? {
        facts.first { $0.afterHours > hours }
    }

    /// How far from the last reached milestone (or the quit moment) to the next one, 0...1; `nil`
    /// when every milestone is reached. For the progress bar on Home.
    func milestoneProgress(afterHours hours: Double) -> Double? {
        guard let next = nextFact(afterHours: hours) else { return nil }
        let start = facts.last { $0.afterHours <= hours }?.afterHours ?? 0
        let span = next.afterHours - start
        guard span > 0 else { return 0 }
        return min(max((hours - start) / span, 0), 1)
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

    /// The unit after the number in a countdown, "day" or "days" (in the case that follows "in" in
    /// every language, e.g. German "Tag" / "Tagen"). The list holds the singular, then the plural.
    func countdownUnit(daysLeft: Int, language: AppLanguage) -> String {
        let units = fallbacks["countdownUnit"]?[language.rawValue]
            ?? fallbacks["countdownUnit"]?[AppLanguage.en.rawValue] ?? []
        guard units.count == 2 else { return "" }
        return daysLeft == 1 ? units[0] : units[1]
    }

    /// The pre-quit-date morning message: a countdown with the person's first reason. The variant
    /// follows the number of days, so consecutive mornings read differently. Without a reason the
    /// reason sentence is dropped. `tip` (see `dailyTip`) is added at the end.
    func countdownText(daysLeft: Int, reason: String?, language: AppLanguage, tip: String? = nil) -> String {
        let left = max(0, daysLeft)
        let cleaned = reason?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ".!?;,:"))
        let template = fallback(left == 0 ? .countdownToday : .countdown, language: language, index: left)
        let text = CoachService.render(template, values: [
            "days": "\(left) \(countdownUnit(daysLeft: left, language: language))",
            "reason": cleaned,
        ])
        return [text, tip].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: - Daily tips

    /// The morning message's tip for one calendar day. With triggers, days alternate: even days warn
    /// about one of the person's top triggers (in turn) with a tip for it, odd days bring a general
    /// challenge. Without triggers every day is a challenge. `beforeQuit` keeps only the challenges
    /// that make sense before the quit date. Curated text only: the model may reword it, never invent it.
    func dailyTip(dayNumber: Int, triggers: [Trigger], beforeQuit: Bool, language: AppLanguage) -> String? {
        let usable = triggers.filter { !(tips.triggers[$0.rawValue] ?? []).isEmpty }
        let challenges = tips.challenges.filter { !beforeQuit || $0.beforeQuit }
        let item: [String: String]?
        if !usable.isEmpty, Self.wrap(dayNumber, 2) == 0 {
            let round = Self.floorDiv(dayNumber, 2)
            let trigger = usable[Self.wrap(round, usable.count)]
            let list = tips.triggers[trigger.rawValue] ?? []
            item = list[Self.wrap(Self.floorDiv(round, usable.count), list.count)]
        } else if !challenges.isEmpty {
            let round = usable.isEmpty ? dayNumber : Self.floorDiv(dayNumber, 2)
            item = challenges[Self.wrap(round, challenges.count)].text
        } else {
            item = nil
        }
        return item.flatMap { $0[language.rawValue] ?? $0[AppLanguage.en.rawValue] }
    }

    func dailyTipCount(for trigger: Trigger) -> Int { tips.triggers[trigger.rawValue]?.count ?? 0 }

    func challengeCount(beforeQuit: Bool) -> Int { tips.challenges.filter { !beforeQuit || $0.beforeQuit }.count }

    /// Every tip and challenge, by language code (for content tests).
    var allDailyTips: [[String: String]] {
        tips.triggers.values.flatMap { $0 } + tips.challenges.map(\.text)
    }

    private static func wrap(_ value: Int, _ count: Int) -> Int { ((value % count) + count) % count }
    private static func floorDiv(_ value: Int, _ divisor: Int) -> Int { (value - wrap(value, divisor)) / divisor }

    /// The line for a region, named in `language` where the service has an official name in it and by its
    /// primary name otherwise. The default line (112) is named in each language.
    func crisisLine(regionCode: String?, language: AppLanguage) -> CrisisLine {
        guard let code = regionCode?.uppercased(), let line = crisisLines[code] else {
            let name = defaultCrisisLine.names[language.rawValue]
                ?? defaultCrisisLine.names[AppLanguage.en.rawValue] ?? ""
            return CrisisLine(name: name, phone: defaultCrisisLine.phone, url: defaultCrisisLine.url)
        }
        return CrisisLine(name: line.names?[language.rawValue] ?? line.name, phone: line.phone, url: line.url)
    }

    /// The emergency number for a region, 112 when the region is unknown.
    func emergencyLine(regionCode: String?, language: AppLanguage) -> EmergencyLine {
        let phone = regionCode.flatMap { emergency.regions[$0.uppercased()] } ?? emergency.default
        let name = emergency.names[language.rawValue] ?? emergency.names[AppLanguage.en.rawValue] ?? ""
        return EmergencyLine(name: name, phone: phone)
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
