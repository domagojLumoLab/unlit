import Testing
@testable import Unlit

struct LaunchIntroTests {
    @Test func staysUntilTheAppIsReady() {
        #expect(!LaunchIntro.canFinish(flow: .loading, heldLongEnough: true))
    }

    @Test func staysUntilTheAnimationHasPlayed() {
        #expect(!LaunchIntro.canFinish(flow: .main, heldLongEnough: false))
    }

    @Test func finishesOnceReadyAndPlayed() {
        #expect(LaunchIntro.canFinish(flow: .main, heldLongEnough: true))
        #expect(LaunchIntro.canFinish(flow: .onboarding, heldLongEnough: true))
        #expect(LaunchIntro.canFinish(flow: .storageError, heldLongEnough: true))
    }

    @Test func isShort_andShorterWithReduceMotion() {
        let full = LaunchIntro.holdDuration(reduceMotion: false)
        let reduced = LaunchIntro.holdDuration(reduceMotion: true)
        #expect(full <= .milliseconds(2000))
        #expect(reduced < full)
    }

    @Test func holdsUntilTheLungHasHealedAndTheNameIsWritten() {
        let full = LaunchIntro.holdDuration(reduceMotion: false)
        #expect(full >= .seconds(LaunchIntro.Timing.titleEnd))
        #expect(LaunchIntro.Timing.titleStart >= LaunchIntro.Timing.healEnd - 0.2)
    }
}
