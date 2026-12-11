import Testing
import Foundation
@testable import Unlit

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

    @Test func freshFact_onlyWhenReachedInTheWindow() {
        #expect(catalog.fact(forHours: 94, reachedAfter: 70)?.id == "bronchi72h")
        #expect(catalog.fact(forHours: 290, reachedAfter: 266) == nil)
        #expect(catalog.fact(forHours: 0.1, reachedAfter: 0) == nil)
    }

    @Test func fact_beforeFirstMilestone_isNil() {
        #expect(catalog.fact(forHours: 0.1, language: .en) == nil)
    }

    @Test func nextFact_isFirstNotYetReached() {
        #expect(catalog.nextFact(afterHours: 72)?.afterHours ?? 0 > 72)
        #expect(catalog.nextFact(afterHours: 1_000_000) == nil)
    }

    @Test func milestoneProgress_betweenFacts() throws {
        let previous = try #require(catalog.fact(forHours: 72, language: .en))
        let next = try #require(catalog.nextFact(afterHours: 72))
        let halfway = (previous.afterHours + next.afterHours) / 2
        let progress = try #require(catalog.milestoneProgress(afterHours: halfway))
        #expect(abs(progress - 0.5) < 0.0001)
    }

    @Test func milestoneProgress_beforeFirstFact_countsFromZero() throws {
        let first = try #require(catalog.nextFact(afterHours: 0))
        let progress = try #require(catalog.milestoneProgress(afterHours: first.afterHours / 2))
        #expect(abs(progress - 0.5) < 0.0001)
        #expect(catalog.milestoneProgress(afterHours: 0) == 0)
    }

    @Test func milestoneProgress_afterLastFact_isNil() {
        #expect(catalog.milestoneProgress(afterHours: 1_000_000) == nil)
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

    /// A regional line is named in the user's language where the service has an official name in it, and
    /// by its primary name otherwise.
    @Test func regionalCrisisLineNames_followTheLanguage_withFallbackToThePrimaryName() {
        func name(_ region: String, _ language: AppLanguage) -> String {
            catalog.crisisLine(regionCode: region, language: language).name
        }
        // Switzerland: three official names.
        #expect(name("CH", .de) == "Die Dargebotene Hand")
        #expect(name("CH", .en) == "Die Dargebotene Hand")
        #expect(name("CH", .es) == "Die Dargebotene Hand")
        #expect(name("CH", .fr) == "La Main Tendue")
        #expect(name("CH", .it) == "Telefono Amico")
        // Canada: an official French name.
        #expect(name("CA", .fr) == "9-8-8 : Ligne d'aide en cas de crise de suicide")
        #expect(name("CA", .en) == "988 Suicide Crisis Helpline")
        #expect(name("CA", .de) == "988 Suicide Crisis Helpline")
        // United States: an official Spanish name.
        #expect(name("US", .es) == "Línea 988 de Prevención del Suicidio y Crisis")
        #expect(name("US", .en) == "988 Suicide & Crisis Lifeline")
        #expect(name("US", .fr) == "988 Suicide & Crisis Lifeline")
        // Lines with one official name keep it everywhere.
        for language in AppLanguage.allCases {
            #expect(name("DE", language) == "TelefonSeelsorge")
            #expect(name("AT", language) == "TelefonSeelsorge")
            #expect(name("FR", language) == "3114 - Numéro national de prévention du suicide")
            #expect(name("ES", language) == "Línea 024 de atención a la conducta suicida")
            #expect(name("IT", language) == "Telefono Amico")
            #expect(name("GB", language) == "Samaritans")
            #expect(name("IE", language) == "Samaritans")
        }
        for region in ["DE", "AT", "CH", "FR", "ES", "IT", "GB", "IE", "US", "CA"] {
            for language in AppLanguage.allCases {
                #expect(!name(region, language).isEmpty, "\(region) \(language)")
            }
        }
    }

    // MARK: - Typography of the content files

    /// No "--", and no hyphen glued to a space inside a phrase ("Parle- leur"). German suspended hyphens
    /// ("Geschmacks- und Geruchssinn") are correct and allowed.
    @Test func contentStrings_haveNoBrokenHyphens() throws {
        func strings(_ file: String) throws -> [(String, String)] {
            let url = try #require(Bundle.main.url(forResource: file, withExtension: "json"))
            let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
            switch object {
            case let table as [String: [String: [String]]]:
                return table.flatMap { kind, byLanguage in byLanguage.flatMap { lang, list in list.map { (lang, "\(kind): \($0)") } } }
            case let facts as [[String: Any]]:
                return facts.flatMap { fact in ((fact["text"] as? [String: String]) ?? [:]).map { ($0.key, $0.value) } }
            default:
                return []
            }
        }
        let glued = try Regex(#"[\p{L}\p{N}]-\s|\s-[\p{L}\p{N}]"#)
        for file in ["FallbackReplies", "RecoveryFacts"] {
            let all = try strings(file)
            #expect(all.count > 50, "\(file)")
            for (language, text) in all {
                #expect(!text.contains("--"), "\(file) \(language): \(text)")
                if language != "de" {
                    #expect(text.firstMatch(of: glued) == nil, "\(file) \(language): \(text)")
                }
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

    /// The reason is the person's own words ("For my kids"), so it never sits inside a sentence
    /// ("Keep For my kids in mind today"): it always follows a colon, where any wording reads well.
    @Test func reason_alwaysFollowsAColon() {
        for language in AppLanguage.allCases {
            for kind in [FallbackKind.morning, .countdown, .countdownToday] {
                for text in catalog.rawFallbackVariants(kind: kind, language: language) ?? [] where text.contains("{reason}") {
                    let ok = text.contains(": {reason}") || text.contains(" : {reason}")
                    #expect(ok, "\(kind) \(language): \(text)")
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

    @Test(arguments: [("US", "911"), ("CA", "911"), ("GB", "999"), ("IE", "112"), ("DE", "112"), ("FR", "112"),
                      ("ES", "112"), ("IT", "112"), ("AT", "112"), ("CH", "112"), ("HR", "112"), ("ZZ", "112")])
    func emergencyLine_perRegion(region: String, number: String) {
        #expect(catalog.emergencyLine(regionCode: region, language: .en).phone == number)
        #expect(catalog.emergencyLine(regionCode: region.lowercased(), language: .en).phone == number)
    }

    @Test func emergencyLine_isNotTheCrisisLine_andIsNamedPerLanguage() {
        #expect(catalog.emergencyLine(regionCode: "US", language: .en).phone != catalog.crisisLine(regionCode: "US", language: .en).phone)
        #expect(catalog.emergencyLine(regionCode: nil, language: .en).phone == "112")
        let names = AppLanguage.allCases.map { catalog.emergencyLine(regionCode: "DE", language: $0).name }
        #expect(Set(names).count == 5, "\(names)")
    }

    @Test func urgentTemplates_carryThePhonePlaceholder() {
        for language in AppLanguage.allCases {
            for text in catalog.rawFallbackVariants(kind: .urgentSymptom, language: language) ?? [] {
                #expect(text.contains("{phone}"), "\(language): \(text)")
            }
        }
    }

    /// Final review I-6: the bundled privacy manifest declares no tracking, no collected data and a
    /// reason for every required-reason API category the app uses.
    @Test func privacyManifest_isBundled_withNoTrackingAndRequiredReasons() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        #expect(plist["NSPrivacyTracking"] as? Bool == false)
        #expect((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let types = (plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]]) ?? []
        var reasons: [String: [String]] = [:]
        for entry in types {
            if let type = entry["NSPrivacyAccessedAPIType"] as? String {
                reasons[type] = entry["NSPrivacyAccessedAPITypeReasons"] as? [String]
            }
        }
        #expect(reasons["NSPrivacyAccessedAPICategoryUserDefaults"] == ["CA92.1"])
        #expect(reasons["NSPrivacyAccessedAPICategoryDiskSpace"] == ["E174.1"])
        #expect(reasons["NSPrivacyAccessedAPICategoryFileTimestamp"] == ["C617.1"])
    }
}
