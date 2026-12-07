import Testing
import Foundation
@testable import Unlit

struct DailyTipsTests {
    static let catalog = ContentCatalog()
    var catalog: ContentCatalog { Self.catalog }
    static let tipTriggers = Trigger.allCases.filter { $0 != .other }

    // MARK: - Content

    @Test func everyTipIsInAllFiveLanguages_withoutPlaceholdersOrDigits() {
        let all = catalog.allDailyTips
        #expect(all.count == 32)
        for tip in all {
            for language in AppLanguage.allCases {
                let text = tip[language.rawValue] ?? ""
                #expect(!text.isEmpty, "\(language): \(tip)")
                #expect(!text.contains("{"), "\(text)")
                // Digits would trip the coach's number check when the model repeats the tip.
                #expect(!text.contains { $0.isNumber }, "\(text)")
            }
        }
    }

    @Test func everyTriggerExceptOtherHasTips_andSomeChallengesFitBeforeTheQuitDate() {
        for trigger in Self.tipTriggers {
            #expect(catalog.dailyTipCount(for: trigger) >= 4, "\(trigger)")
        }
        #expect(catalog.dailyTipCount(for: .other) == 0)
        #expect(catalog.challengeCount(beforeQuit: true) >= 4)
        #expect(catalog.challengeCount(beforeQuit: false) == 8)
    }

    /// The model may pass a tip on almost word for word, so every tip must pass the reply filter.
    @Test func everyTipPassesTheSafetyFilter() {
        for tip in catalog.allDailyTips {
            for language in AppLanguage.allCases {
                let text = tip[language.rawValue] ?? ""
                #expect(SafetyFilterTests.sharedFilter.check(reply: text, language: language, allowedNumbers: []) == .ok, "\(text)")
            }
        }
    }

    @Test func frenchUsesANoBreakSpaceBeforeDoublePunctuation() {
        for tip in catalog.allDailyTips {
            let text = tip["fr"] ?? ""
            for mark in [":", "?", "!", ";", "»"] {
                #expect(!text.contains(" \(mark)"), "\(text)")
            }
        }
    }

    // MARK: - Selection

    @Test func noTriggers_everyDayIsAChallenge_andConsecutiveDaysDiffer() {
        let tips = (100..<108).map { catalog.dailyTip(dayNumber: $0, triggers: [], beforeQuit: false, language: .en) }
        #expect(tips.allSatisfy { $0?.hasPrefix("Today's small challenge") == true })
        #expect(Set(tips).count == 8)
    }

    @Test func withTriggers_daysAlternateBetweenTriggerTipAndChallenge() {
        let even = catalog.dailyTip(dayNumber: 200, triggers: [.coffee], beforeQuit: false, language: .en) ?? ""
        let odd = catalog.dailyTip(dayNumber: 201, triggers: [.coffee], beforeQuit: false, language: .en) ?? ""
        #expect(even.localizedCaseInsensitiveContains("coffee"))
        #expect(odd.hasPrefix("Today's small challenge"))
    }

    @Test func triggerDays_cycleThroughTheTopTriggers() {
        let triggers: [Trigger] = [.coffee, .stress, .alcohol]
        let tips = [200, 202, 204].compactMap {
            catalog.dailyTip(dayNumber: $0, triggers: triggers, beforeQuit: false, language: .en)
        }
        #expect(tips.contains { $0.contains("Coffee") || $0.contains("coffee") })
        #expect(tips.contains { $0.contains("Stress") || $0.contains("stress") })
        #expect(tips.contains { $0.contains("Alcohol") || $0.contains("out tonight") })
    }

    @Test func otherTriggerIsIgnored() {
        let tip = catalog.dailyTip(dayNumber: 200, triggers: [.other], beforeQuit: false, language: .en) ?? ""
        #expect(tip.hasPrefix("Today's small challenge"))
    }

    @Test func beforeQuit_onlyChallengesThatFitBeforeQuitting() {
        let tips = (0..<40).compactMap { catalog.dailyTip(dayNumber: $0, triggers: [], beforeQuit: true, language: .en) }
        #expect(!tips.contains { $0.contains("since you quit") || $0.contains("money you save") || $0.contains("how many days") })
    }

    @Test func negativeDayNumbers_stillGiveATip() {
        #expect(catalog.dailyTip(dayNumber: -3, triggers: [.coffee], beforeQuit: false, language: .de) != nil)
    }

    // MARK: - Top triggers

    @Test func topTriggers_mostFrequentFirst_otherDropped_atMostThree() {
        let day = Date(timeIntervalSince1970: 0)
        let log: [SmokeLogEntry] = [.coffee, .coffee, .stress, .other, .other, .other, .boredom, .social, .social]
            .map { SmokeLogEntry(id: UUID(), date: day, trigger: $0) }
        let slips = [Slip(id: UUID(), date: day, cigarettes: 1, trigger: .social), Slip(id: UUID(), date: day, cigarettes: 1, trigger: nil)]
        #expect(Trigger.top(smokeLog: log, slips: slips) == [.social, .coffee, .stress])
        // Ties keep the order of `Trigger.allCases` (stress before boredom).
    }
}
