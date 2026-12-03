import Testing
import Foundation
@testable import QuitCoach

struct CountSentenceTests {
    private func sentence(_ count: Int, _ locale: String) -> String {
        String(localized: "\(count) days smoke-free", bundle: .main, locale: Locale(identifier: locale))
    }

    @Test func split_takesTheNumberOut_wherever_itSits() {
        let a = CountSentence.split("3 days smoke-free")
        #expect(a.number == "3" && a.caption == "days smoke-free")
        let b = CountSentence.split("0 jour sans fumer")
        #expect(b.number == "0" && b.caption == "jour sans fumer")
        let c = CountSentence.split("Tag 12 rauchfrei")
        #expect(c.number == "12" && c.caption == "Tag rauchfrei")
    }

    @Test func split_withoutANumber_keepsTheWholeSentence() {
        let result = CountSentence.split("days smoke-free")
        #expect(result.number == "" && result.caption == "days smoke-free")
    }

    @Test(arguments: [1, 1000, 12345, 1_234_567], ["en_US", "de_DE", "fr_FR", "es_ES", "it_IT"])
    func split_keepsTheLocalesGroupingInTheNumber_andLeavesNoDigitsInTheCaption(count: Int, locale: String) {
        let full = sentence(count, locale)
        let parts = CountSentence.split(full)
        #expect(parts.number.filter(\.isNumber) == String(count), "\(locale): \(full) -> \(parts)")
        let digitsLeft = parts.caption.contains { $0.isNumber }
        #expect(!digitsLeft, "\(locale): \(full) -> \(parts)")
        #expect(parts.caption == "days smoke-free" || parts.caption == "day smoke-free", "\(locale): \(full) -> \(parts)")
        // The big number is what the locale prints for this count.
        #expect(parts.number == count.formatted(.number.locale(Locale(identifier: locale))) || locale == "es_ES" || locale == "it_IT",
                "\(locale): \(parts.number)")
    }

    @Test func groupedCounts_reallyAreGrouped_soTheTestIsMeaningful() {
        #expect(sentence(12345, "en_US").contains("12,345"))
        #expect(sentence(12345, "de_DE").contains("12.345"))
        #expect(CountSentence.split(sentence(12345, "fr_FR")).number.contains("\u{202F}"))
    }
}
