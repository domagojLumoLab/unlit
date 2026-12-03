import Testing
@testable import QuitCoach

@MainActor
struct ModelLabViewModelTests {
    @Test func runProbe_reportsFirstTokenAndRate() async throws {
        let fake = ScriptedCoachModel(
            tokens: Array(repeating: "calm ", count: 10),
            tokenDelay: .milliseconds(50)
        )
        let vm = ModelLabViewModel(model: fake)

        await vm.runProbe(times: 20)

        let result = try #require(vm.runs.first)
        #expect(result.firstTokenSeconds >= 0.05)
        #expect(result.tokensPerSecond > 0)
        #expect(vm.runs.count == 20)
    }

    @Test func runProbe_keepsLastReplyText() async {
        let fake = ScriptedCoachModel(tokens: ["Breathe ", "slowly."])
        let vm = ModelLabViewModel(model: fake)

        await vm.runProbe(times: 1)

        #expect(vm.lastReply == "Breathe slowly.")
    }

    @Test func runProbe_modelFailsMidStream_stopsAndReportsError() async {
        let fake = ScriptedCoachModel(tokens: ["a", "b", "c", "d"], failAfter: 2)
        let vm = ModelLabViewModel(model: fake)

        await vm.runProbe(times: 5)

        #expect(vm.runs.isEmpty)
        #expect(vm.errorMessage != nil)
    }
}
