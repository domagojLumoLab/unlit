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
                let variants = Set((0..<5).map { catalog.fallback(kind, language: language, index: $0) })
                #expect(variants.count == 5, "\(kind) \(language)")
                #expect(!variants.contains(""))
            }
        }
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
            let line = catalog.crisisLine(regionCode: region)
            #expect(line.phone == "112")
            #expect(line.url.absoluteString == "https://findahelpline.com")
        }
    }

    @Test func crisisLine_knownRegions() {
        #expect(catalog.crisisLine(regionCode: "DE").phone == "0800 111 0 111")
        #expect(catalog.crisisLine(regionCode: "us").phone == "988")
        for region in ["DE", "AT", "CH", "FR", "ES", "IT", "GB", "IE", "US", "CA"] {
            #expect(catalog.crisisLine(regionCode: region).phone != "112", "\(region)")
        }
    }
}
