import Testing
import Foundation
@testable import QuitCoach

struct ContentCatalogTests {
    let catalog = ContentCatalog()

    @Test func resolve_hr_fallsBackToEnglish() {
        #expect(AppLanguage.resolve(preferred: ["hr-HR"]) == .en)
    }

    @Test func resolve_deAT_isGerman() {
        #expect(AppLanguage.resolve(preferred: ["de-AT"]) == .de)
    }

    @Test func resolve_skipsUnsupportedAndPicksFirstSupported() {
        #expect(AppLanguage.resolve(preferred: ["hr-HR", "fr_CA"]) == .fr)
        #expect(AppLanguage.resolve(preferred: []) == .en)
    }

    @Test func everyFact_hasAllFiveLanguages() {
        #expect(catalog.facts.count >= 10)
        for fact in catalog.facts {
            for language in AppLanguage.allCases {
                let text = fact.text[language.rawValue] ?? ""
                #expect(!text.isEmpty, "\(fact.id) missing \(language.rawValue)")
            }
            #expect(!fact.source.isEmpty)
        }
    }

    @Test func everyFallbackKind_hasAtLeastFivePerLanguage() {
        for kind in FallbackKind.allCases {
            for language in AppLanguage.allCases {
                let raw = catalog.rawFallbackVariants(kind: kind, language: language)
                #expect(raw != nil, "\(kind) has no own entry for \(language)")
                #expect(Set(raw ?? []).count >= 5, "\(kind) \(language)")
                #expect(!(raw ?? []).contains(""))
            }
        }
    }

    @Test func rawFallbackCheck_reportsMissingLanguage() throws {
        let json = #"{"crisis":{"en":["a","b","c","d","e"]}}"#
        let table = try JSONDecoder().decode([String: [String: [String]]].self, from: Data(json.utf8))
        #expect(ContentCatalog.rawVariants(in: table, kind: .crisis, language: .en)?.count == 5)
        #expect(ContentCatalog.rawVariants(in: table, kind: .crisis, language: .it) == nil)
        #expect(ContentCatalog.rawVariants(in: table, kind: .medical, language: .en) == nil)
    }

    @Test func morningTemplates_havePlaceholders() {
        for language in AppLanguage.allCases {
            for i in 0..<5 {
                let text = catalog.fallback(.morning, language: language, index: i)
                for placeholder in ["{day}", "{money}", "{reason}", "{fact}"] {
                    #expect(text.contains(placeholder), "\(language) #\(i) lacks \(placeholder)")
                }
            }
        }
    }

    @Test func fallbackIndex_wrapsAround() {
        let a = catalog.fallback(.craving, language: .en, index: 0)
        let count = catalog.fallbackCount(.craving, language: .en)
        #expect(catalog.fallback(.craving, language: .en, index: count) == a)
        #expect(!catalog.fallback(.craving, language: .en, index: -1).isEmpty)
    }

    @Test func fact_at72h_isBronchi() {
        let fact = catalog.fact(forHours: 72, language: .en)
        #expect(fact?.id == "bronchi72h")
        #expect(fact?.text["en"]?.contains("bronchial tubes relax") == true)
    }

    @Test func fact_beforeFirstMilestone_isNil() {
        #expect(catalog.fact(forHours: 0.1, language: .en) == nil)
    }

    @Test func nextFact_isFirstNotYetReached() {
        #expect(catalog.nextFact(afterHours: 72)?.afterHours ?? 0 > 72)
        #expect(catalog.nextFact(afterHours: 1_000_000) == nil)
    }

    @Test func crisisLine_unknownRegion_is112() {
        for region in [nil, "ZZ", "HR"] as [String?] {
            let line = catalog.crisisLine(regionCode: region, language: .en)
            #expect(line.phone == "112")
            #expect(line.url.absoluteString == "https://findahelpline.com")
        }
    }

    @Test func crisisLine_knownRegions() {
        #expect(catalog.crisisLine(regionCode: "DE", language: .en).phone == "0800 111 0 111")
        #expect(catalog.crisisLine(regionCode: "us", language: .en).phone == "988")
        for region in ["DE", "AT", "CH", "FR", "ES", "IT", "GB", "IE", "US", "CA"] {
            #expect(catalog.crisisLine(regionCode: region, language: .en).phone != "112", "\(region)")
        }
    }

    @Test func defaultCrisisLine_nameIsInTheUsersLanguage() {
        let names = AppLanguage.allCases.map { catalog.crisisLine(regionCode: "ZZ", language: $0).name }
        #expect(Set(names).count == 5, "\(names)")
        #expect(catalog.crisisLine(regionCode: nil, language: .de).name == "Notruf")
        #expect(catalog.crisisLine(regionCode: nil, language: .fr).name == "Urgences")
        #expect(catalog.crisisLine(regionCode: nil, language: .es).name == "Emergencias")
        #expect(catalog.crisisLine(regionCode: nil, language: .en).name == "Emergency")
        for language in AppLanguage.allCases {
            let line = catalog.crisisLine(regionCode: nil, language: language)
            #expect(line.phone == "112" && line.url.absoluteString == "https://findahelpline.com")
        }
    }

    /// The names of the regional lines are proper names of the services (or the number itself) and are
    /// shown as they are in every language; any new entry has to be added here on purpose.
    @Test func regionalCrisisLineNames_areProperNames() {
        let expected: [String: String] = [
            "DE": "TelefonSeelsorge", "AT": "TelefonSeelsorge", "CH": "Die Dargebotene Hand",
            "FR": "3114 - Numéro national de prévention du suicide",
            "ES": "Línea 024 de atención a la conducta suicida", "IT": "Telefono Amico",
            "GB": "Samaritans", "IE": "Samaritans", "US": "988 Suicide & Crisis Lifeline",
            "CA": "988 Suicide Crisis Helpline",
        ]
        for (region, name) in expected {
            for language in AppLanguage.allCases {
                #expect(catalog.crisisLine(regionCode: region, language: language).name == name, "\(region) \(language)")
            }
        }
    }

    @Test func fallbacks_containNoForbiddenTerms() {
        let filter = SafetyFilter()
        for kind in FallbackKind.allCases where kind != .crisis {
            for language in AppLanguage.allCases {
                for text in catalog.rawFallbackVariants(kind: kind, language: language) ?? [] {
                    let verdict = filter.check(reply: text, language: language, allowedNumbers: [])
                    #expect(verdict == .ok, "\(kind) \(language): \(text) -> \(verdict)")
                }
            }
        }
    }

    // MARK: - Countdown (before the quit date)

    @Test func countdownKinds_haveTemplatesInAllFiveLanguages() {
        for language in AppLanguage.allCases {
            for kind in [FallbackKind.countdown, .countdownToday] {
                let raw = catalog.rawFallbackVariants(kind: kind, language: language) ?? []
                #expect(Set(raw).count >= 5, "\(kind) \(language)")
                for text in raw {
                    #expect(text.contains("{reason}"), "\(kind) \(language): \(text)")
                    #expect(text.contains("{days}") == (kind == .countdown), "\(kind) \(language): \(text)")
                }
            }
            for count in [1, 2, 5] {
                #expect(!catalog.countdownUnit(daysLeft: count, language: language).isEmpty, "\(language) \(count)")
            }
            #expect(catalog.countdownUnit(daysLeft: 1, language: language) != catalog.countdownUnit(daysLeft: 2, language: language))
        }
    }

    @Test func countdownText_inEveryLanguage_namesTheDaysAndTheReason() {
        for language in AppLanguage.allCases {
            for left in [1, 3] {
                let text = catalog.countdownText(daysLeft: left, reason: "my kids.", language: language)
                let unit = catalog.countdownUnit(daysLeft: left, language: language)
                #expect(text.contains("\(left) \(unit)"), "\(language): \(text)")
                #expect(text.contains("my kids"), "\(language): \(text)")
                #expect(!text.contains("my kids.."), "trailing punctuation is trimmed: \(text)")
                #expect(!text.contains("{"), "\(language): \(text)")
            }
            let today = catalog.countdownText(daysLeft: 0, reason: nil, language: language)
            #expect(!today.isEmpty && !today.contains("{"), "\(language): \(today)")
            #expect(!today.contains("  "), "\(language): \(today)")
        }
    }

    @Test func countdownText_englishWording() {
        let one = catalog.countdownText(daysLeft: 1, reason: " Health! ", language: .en)
        #expect(one.contains("1 day") && !one.contains("1 days"), "\(one)")
        #expect(one.contains("Health") && !one.contains("Health!"))
        let many = catalog.countdownText(daysLeft: 3, reason: nil, language: .en)
        #expect(many.contains("3 days"))
        #expect(!many.lowercased().contains("reason"), "no dangling reason sentence: \(many)")
        let today = catalog.countdownText(daysLeft: 0, reason: "Health", language: .en)
        #expect(today.lowercased().contains("today") || today.lowercased().contains("here"), "\(today)")
    }

    @Test func countdownKinds_containNoForbiddenTerms() {
        let filter = SafetyFilter()
        for language in AppLanguage.allCases {
            for kind in [FallbackKind.countdown, .countdownToday] {
                for text in catalog.rawFallbackVariants(kind: kind, language: language) ?? [] {
                    let verdict = filter.check(reply: text, language: language, allowedNumbers: [])
                    #expect(verdict == .ok, "\(kind) \(language): \(text) -> \(verdict)")
                }
            }
        }
    }
}
