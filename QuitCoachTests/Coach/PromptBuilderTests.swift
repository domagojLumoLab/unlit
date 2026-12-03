import Testing
import Foundation
@testable import QuitCoach

struct PromptBuilderTests {
    let builder = PromptBuilder()
    static let catalog = ContentCatalog()

    static func profile(reasons: [String] = ["my daughter"]) -> QuitProfile {
        QuitProfile(
            phase: .quit,
            streakStart: Date(timeIntervalSince1970: 0),
            cigarettesPerDay: 20,
            cigarettesPerPack: 20,
            packPrice: 6,
            currencyCode: "EUR",
            reasons: reasons
        )
    }

    static func snapshot(days: Int = 3, money: Decimal = 18) -> ProgressSnapshot {
        ProgressSnapshot(
            daysSmokeFree: days,
            hoursSmokeFree: Double(days) * 24 + 4,
            cigarettesNotSmoked: days * 20,
            moneySaved: money,
            totalSmokeFreeDays: days
        )
    }

    @Test func system_hr_isEnglish() {
        let language = AppLanguage.resolve(preferred: ["hr"])
        #expect(builder.system(language: language).contains("Reply only in English"))
    }

    @Test(arguments: [
        (AppLanguage.en, "English"), (.de, "German"), (.fr, "French"), (.es, "Spanish"), (.it, "Italian"),
    ])
    func system_namesReplyLanguage(language: AppLanguage, name: String) {
        #expect(builder.system(language: language).contains("Reply only in \(name)"))
    }

    @Test(arguments: [
        (AppLanguage.en, "Address the person as \"you\""),
        (.de, "informal \"du\" (never \"Sie\")"),
        (.fr, "informal \"tu\" (never \"vous\")"),
        (.es, "informal \"tú\" (never \"usted\")"),
        (.it, "informal \"tu\" (never \"Lei\")"),
    ])
    func system_asksForInformalAddress(language: AppLanguage, phrase: String) {
        #expect(builder.system(language: language).contains(phrase))
    }

    @Test func system_containsGlobalRules() {
        let system = builder.system(language: .de).lowercased()
        for needle in ["2 to 4 sentences", "moraliz", "just one", "cut down", "nicotine", "patch",
                       "gum", "vape", "snus", "doctor", "never invent", "one sentence"] {
            #expect(system.contains(needle), "missing: \(needle)")
        }
    }

    @Test func morning_allowedNumbers_containDayAndMoney() {
        let fact = Self.catalog.fact(forHours: 76, language: .en)
        let task = CoachTask.morning(snapshot: Self.snapshot(), profile: Self.profile(), fact: fact)
        let prompt = builder.user(for: task, language: .en)
        for number in ["3", "18", "18.00", "18,00", "60", "76", "72"] {
            #expect(prompt.allowedNumbers.contains(number), "missing \(number)")
        }
        #expect(prompt.text.contains("€18.00"))
        #expect(prompt.text.contains(fact!.text(in: .en)))
        #expect(prompt.text.contains("my daughter"))
    }

    @Test func morning_fractionalMoney_allowsAllForms_localeFormatted() {
        let fact = Self.catalog.fact(forHours: 400, language: .de)
        let task = CoachTask.morning(snapshot: Self.snapshot(days: 16, money: 18.5), profile: Self.profile(), fact: fact)
        let prompt = builder.user(for: task, language: .de)
        for number in ["16", "18.5", "18,5", "18.50", "18,50", "2", "12"] {
            #expect(prompt.allowedNumbers.contains(number), "missing \(number)")
        }
        #expect(prompt.text.contains("18,50") && prompt.text.contains("€"))
        #expect(prompt.allowedNumbers.contains { $0.contains("18,50") && $0.contains("€") })
    }

    @Test func morning_allowedNumbers_passSafetyFilter_forEchoedValues() {
        let fact = Self.catalog.fact(forHours: 76, language: .en)
        let task = CoachTask.morning(snapshot: Self.snapshot(), profile: Self.profile(), fact: fact)
        let prompt = builder.user(for: task, language: .en)
        let reply = "Day 3, and you've saved €18.00 already. After 72 hours breathing becomes easier."
        #expect(SafetyFilterTests.sharedFilter.check(reply: reply, language: .en, allowedNumbers: prompt.allowedNumbers) == .ok)
    }

    @Test func morning_reasonDigits_areAllowed() {
        let task = CoachTask.morning(snapshot: Self.snapshot(), profile: Self.profile(reasons: ["my 2 kids"]), fact: nil)
        #expect(builder.user(for: task, language: .en).allowedNumbers.contains("2"))
    }

    @Test func craving_includesUserTextAndHistory_noNumbersFromUser() {
        let history = [
            ChatTurn(role: .user, text: "Work was awful."),
            ChatTurn(role: .coach, text: "That sounds hard."),
        ]
        let task = CoachTask.craving(userText: "I want 1 so badly", history: history)
        let prompt = builder.user(for: task, language: .en)
        #expect(prompt.text.contains("I want 1 so badly"))
        #expect(prompt.text.contains("Work was awful."))
        #expect(prompt.text.contains("That sounds hard."))
        #expect(prompt.allowedNumbers.isEmpty)
    }

    @Test func evening_includesTextAndDay() {
        let task = CoachTask.evening(
            userText: "Hard day, but I held on.", snapshot: Self.snapshot(days: 5, money: 30), slippedToday: false)
        let prompt = builder.user(for: task, language: .fr)
        #expect(prompt.text.contains("Hard day, but I held on."))
        #expect(prompt.allowedNumbers.contains("5"))
        #expect(!prompt.text.contains("smoked today"))
    }

    @Test func evening_afterSlip_asksForAKindReplyWithoutJudgement() {
        let task = CoachTask.evening(
            userText: "I smoked after work.", snapshot: Self.snapshot(days: 0, money: 30), slippedToday: true)
        let prompt = builder.user(for: task, language: .en)
        #expect(prompt.text.contains("I smoked after work."))
        #expect(prompt.text.contains("smoked today"))
        #expect(prompt.text.contains("without judgment"))
        #expect(prompt.text.contains("fresh start"))
        // No new numbers beyond the day count.
        #expect(prompt.allowedNumbers == ["0"])
    }
}
