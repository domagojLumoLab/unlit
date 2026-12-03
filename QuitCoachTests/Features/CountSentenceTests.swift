import Testing
@testable import QuitCoach

struct CountSentenceTests {
    @Test func split_takesTheNumberOut_wherever_itSits() {
        let a = CountSentence.split("3 days smoke-free", count: 3)
        #expect(a.number == "3" && a.caption == "days smoke-free")
        let b = CountSentence.split("0 jour sans fumer", count: 0)
        #expect(b.number == "0" && b.caption == "jour sans fumer")
        let c = CountSentence.split("Tag 12 rauchfrei", count: 12)
        #expect(c.number == "12" && c.caption == "Tag rauchfrei")
    }

    @Test func split_withoutTheNumber_keepsTheWholeSentence() {
        let result = CountSentence.split("days smoke-free", count: 5)
        #expect(result.number == "5" && result.caption == "days smoke-free")
    }
}
