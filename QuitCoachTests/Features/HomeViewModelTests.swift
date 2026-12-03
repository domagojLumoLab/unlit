import Testing
import Foundation
import Combine
@testable import QuitCoach

@MainActor
struct HomeViewModelTests {
    static let catalog = ContentCatalog()
    nonisolated static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()
    /// 2026-12-03 12:00 UTC.
    nonisolated static let now = Date(timeIntervalSince1970: 1_796_299_200)
    static let day: TimeInterval = 86_400

    @MainActor final class Recorder {
        var routes: [MainRoute] = []
        var profiles: [QuitProfile] = []
    }

    struct Harness {
        let vm: HomeViewModel
        let store: InMemoryStore
        let recorder: Recorder
        let clock: PassthroughSubject<Date, Never>
    }

    static func quitProfile(mode: RelapseMode = .restart, daysAgo: Int = 10) -> QuitProfile {
        let start = calendar.startOfDay(for: now.addingTimeInterval(-Double(daysAgo) * day))
        return QuitProfile(
            phase: .quit, streakStart: start, cigarettesPerDay: 20, cigarettesPerPack: 20,
            packPrice: 10, currencyCode: "EUR", reasons: ["my daughter"], relapseMode: mode,
            savingsAccrualStart: start
        )
    }

    static func preparingProfile(quitIn days: Int) -> QuitProfile {
        let quit = calendar.startOfDay(for: now.addingTimeInterval(Double(days) * day))
        return QuitProfile(
            phase: .preparing(quitDate: quit), cigarettesPerDay: 20, cigarettesPerPack: 20,
            packPrice: 10, currencyCode: "EUR"
        )
    }

    func harness(_ profile: QuitProfile, store: InMemoryStore? = nil) async -> Harness {
        let store = store ?? InMemoryStore(profile: profile)
        let recorder = Recorder()
        let clock = PassthroughSubject<Date, Never>()
        let vm = HomeViewModel(
            profile: profile, profiles: store, journal: store, catalog: Self.catalog, language: .en,
            todayMessage: { day in MorningMessage(date: day, text: "Good morning", isAIGenerated: false) },
            now: { Self.now }, calendar: Self.calendar,
            onRoute: { recorder.routes.append($0) },
            onProfileChange: { recorder.profiles.append($0) }
        )
        await vm.load()
        vm.bind(clock: clock.eraseToAnyPublisher())
        return Harness(vm: vm, store: store, recorder: recorder, clock: clock)
    }

    @Test func tick_updatesSnapshot() async {
        let h = await harness(Self.quitProfile())
        #expect(h.vm.snapshot.daysSmokeFree == 10)
        h.clock.send(Self.now.addingTimeInterval(2 * Self.day))
        #expect(h.vm.snapshot.daysSmokeFree == 12)
        #expect(h.vm.nextFact != nil)
    }

    @Test func logSlip_restartMode_resetsDays_keepsMoney() async {
        let h = await harness(Self.quitProfile(mode: .restart))
        let before = h.vm.snapshot.moneySaved
        #expect(before > 0)
        let ok = await h.vm.logSlip(cigarettes: 2, trigger: .stress)
        #expect(ok)
        #expect(h.vm.snapshot.daysSmokeFree == 0)
        #expect(h.vm.snapshot.moneySaved == before - 1)  // 2 cigarettes at 0.50
        #expect(h.recorder.profiles.count == 1)
        #expect(h.recorder.profiles.first?.streakStart == Self.now)
        #expect(try await h.store.load()?.streakStart == Self.now)
        #expect(try await h.store.slips().count == 1)
    }

    @Test func logSlip_continueMode_keepsDays() async {
        let h = await harness(Self.quitProfile(mode: .continueAndLog))
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        #expect(h.vm.snapshot.daysSmokeFree == 10)
        #expect(try await h.store.slips().count == 1)
    }

    @Test func logSlip_validatesInput() async {
        let h = await harness(Self.quitProfile())
        #expect(await h.vm.logSlip(cigarettes: 0, trigger: nil) == false)
        #expect(await h.vm.logSlip(cigarettes: 21, trigger: nil) == false)
        #expect(await h.vm.logSlip(cigarettes: 1, trigger: nil, date: Self.now.addingTimeInterval(60)) == false)
        #expect(try await h.store.slips().isEmpty)
        #expect(h.recorder.profiles.isEmpty)
        #expect(await h.vm.logSlip(cigarettes: 20, trigger: nil, date: Self.now) == true)
    }

    @Test func logSlip_showsEveningSlipMessage_withoutJudgementOrAlternatives() async {
        let h = await harness(Self.quitProfile())
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        let message = h.vm.slipMessage ?? ""
        let templates = (0..<Self.catalog.fallbackCount(.eveningSlip, language: .en)).map {
            Self.catalog.fallback(.eveningSlip, language: .en, index: $0)
        }
        #expect(templates.contains(message))
        let lowered = message.lowercased()
        for word in ["patch", "gum", "vape", "snus", "nicotine", "just one", "failed", "weak"] {
            #expect(!lowered.contains(word))
        }
    }

    @Test func preparing_topTriggers_sortedByCount() async {
        let h = await harness(Self.preparingProfile(quitIn: 5))
        for trigger in [Trigger.coffee, .stress, .coffee, .boredom, .coffee, .stress, .social] {
            await h.vm.logSmoke(trigger: trigger)
        }
        #expect(h.vm.topTriggers.map(\.trigger) == [.coffee, .stress, .boredom])
        #expect(h.vm.topTriggers.map(\.count) == [3, 2, 1])
        #expect(h.vm.topTriggers.count == 3)
        #expect(h.vm.snapshot.daysSmokeFree == 0)
    }

    @Test func preparing_countdown_andReachingQuitDate() async {
        let h = await harness(Self.preparingProfile(quitIn: 3))
        #expect(h.vm.daysUntilQuit == 3)
        h.clock.send(Self.now.addingTimeInterval(2 * Self.day))
        #expect(h.vm.daysUntilQuit == 1)
        // Midnight of the quit day: the phase moves to quit, countdown ends.
        let quitDay = Self.calendar.startOfDay(for: Self.now.addingTimeInterval(3 * Self.day))
        h.clock.send(quitDay)
        await h.vm.waitForPendingSave()
        #expect(h.vm.profile.phase == .quit)
        #expect(h.vm.daysUntilQuit == nil)
        #expect(h.recorder.profiles.last?.phase == .quit)
        #expect(h.vm.snapshot.daysSmokeFree == 0)
        h.clock.send(quitDay.addingTimeInterval(Self.day + 3600))
        #expect(h.vm.snapshot.daysSmokeFree == 1)
    }

    @Test func setNewQuitDate_switchesToPreparing() async {
        let h = await harness(Self.quitProfile())
        let before = h.vm.snapshot.moneySaved
        let target = Self.now.addingTimeInterval(3 * Self.day)  // keeps a time of day
        #expect(await h.vm.setNewQuitDate(target))
        #expect(h.vm.profile.phase == .preparing(quitDate: Self.calendar.startOfDay(for: target)))
        #expect(h.vm.snapshot.daysSmokeFree == 0)
        #expect(h.vm.snapshot.moneySaved == before)
        #expect(h.vm.daysUntilQuit == 3)
        #expect(h.recorder.profiles.count == 1)
        #expect(try await h.store.load()?.phase == h.vm.profile.phase)
    }

    @Test func setNewQuitDate_rejectsPastAndTooFar() async {
        let h = await harness(Self.quitProfile())
        #expect(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(-Self.day)) == false)
        #expect(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(61 * Self.day)) == false)
        #expect(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(60 * Self.day)) == true)
        #expect(h.recorder.profiles.count == 1)
    }

    @Test func routes_goThroughClosure() async {
        let h = await harness(Self.quitProfile())
        h.vm.openSOS()
        h.vm.openSlip()
        h.vm.openRecoveryTimeline()
        #expect(h.recorder.routes == [.sos, .slip, .recoveryTimeline])
    }

    @Test func load_setsTodayMessage() async {
        let h = await harness(Self.quitProfile())
        #expect(h.vm.todayMessage?.text == "Good morning")
    }
}
