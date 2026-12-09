import Testing
import FoundationModels
@testable import Unlit

struct AppleIntelligenceStatusTests {
    @Test func available_isReady() {
        #expect(AppleIntelligenceStatus(.available) == .ready)
    }

    @Test func modelNotReady_isPreparing() {
        #expect(AppleIntelligenceStatus(.unavailable(.modelNotReady)) == .preparing)
    }

    @Test func notEnabled_isTurnedOff() {
        #expect(AppleIntelligenceStatus(.unavailable(.appleIntelligenceNotEnabled)) == .turnedOff)
    }

    @Test func deviceNotEligible_isUnsupported() {
        #expect(AppleIntelligenceStatus(.unavailable(.deviceNotEligible)) == .unsupported)
    }

    @Test func gemmaDownload_offeredOnlyWithoutApplesModel() {
        #expect(!AppleIntelligenceStatus.ready.offersGemmaDownload)
        #expect(!AppleIntelligenceStatus.preparing.offersGemmaDownload)
        #expect(AppleIntelligenceStatus.turnedOff.offersGemmaDownload)
        #expect(AppleIntelligenceStatus.unsupported.offersGemmaDownload)
    }
}
