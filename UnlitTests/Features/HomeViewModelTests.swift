import Testing
import Foundation
import Combine
@testable import Unlit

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
        var checkInsOpened = 0
    }

    @MainActor final class MessageLog {
        var calls: [(now: Date, useStored: Bool)] = []
        var text = "Good morning"
    }

    struct Harness {
        var messages = MessageLog()
        let vm: HomeViewModel
        let store: any ProfileStore & JournalStore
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

    static func freshMemory() -> MilestoneMemory {
        MilestoneMemory(defaults: UserDefaults(suiteName: "home-milestones-\(UUID().uuidString)")!)
    }

    func harness(
        _ profile: QuitProfile, store: (any ProfileStore & JournalStore)? = nil, nowProvider: (@MainActor () -> Date)? = nil,
        memory: MilestoneMemory = HomeViewModelTests.freshMemory()
    ) async -> Harness {
        let messageLog = MessageLog()
        let store: any ProfileStore & JournalStore = store ?? InMemoryStore(profile: profile)
        let recorder = Recorder()
        let clock = PassthroughSubject<Date, Never>()
        let vm = HomeViewModel(
            profile: profile, profiles: store, journal: store, catalog: Self.catalog, language: .en,
            todayMessage: { moment, useStored in
                messageLog.calls.append((moment, useStored))
                return MorningMessage(date: moment, text: messageLog.text, isAIGenerated: false)
            },
            now: { nowProvider?() ?? Self.now }, calendar: Self.calendar,
            onRoute: { recorder.routes.append($0) },
            onProfileChange: { recorder.profiles.append($0) },
            milestones: memory,
            onOpenCheckIn: { recorder.checkInsOpened += 1 }
        )
        await vm.load()
        vm.bind(clock: clock.eraseToAnyPublisher())
        await vm.waitForMessage()
        return Harness(messages: messageLog, vm: vm, store: store, recorder: recorder, clock: clock)
    }

    // MARK: Milestone celebrations

    /// A profile whose streak started `hours` before `now`, fresh (no restart).
    static func quitProfile(hoursAgo hours: Double, accrualHoursAgo: Double? = nil) -> QuitProfile {
        let start = now.addingTimeInterval(-hours * 3600)
        return QuitProfile(
            phase: .quit, streakStart: start, cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 10,
            currencyCode: "EUR", savingsAccrualStart: accrualHoursAgo.map { now.addingTimeInterval(-$0 * 3600) } ?? start)
    }

    @Test func celebration_milestonePassesWhileOpen_appears() async {
        let h = await harness(Self.quitProfile(hoursAgo: 23))
        #expect(h.vm.celebration == nil)
        h.clock.send(Self.now.addingTimeInterval(3660))
        #expect(h.vm.celebration?.milestone == .day1)
        #expect(h.vm.celebration?.isRepeat == false)
        #expect(h.vm.celebration?.fact != nil)
        #expect(h.vm.celebration?.moneySaved == h.vm.snapshot.moneySaved)
        #expect(h.vm.celebration?.cigarettesNotSmoked == h.vm.snapshot.cigarettesNotSmoked)
    }

    @Test func celebration_dismiss_marksAndDoesNotReturn() async {
        let memory = Self.freshMemory()
        let profile = Self.quitProfile(hoursAgo: 25)
        let h = await harness(profile, memory: memory)
        #expect(h.vm.celebration?.milestone == .day1)
        h.vm.dismissCelebration()
        #expect(h.vm.celebration == nil)
        h.clock.send(Self.now.addingTimeInterval(60))
        #expect(h.vm.celebration == nil)
        #expect(memory.lastCelebrated(for: profile.streakStart!) == .day1)
        let again = await harness(profile, memory: memory)
        #expect(again.vm.celebration == nil)
    }

    @Test func celebration_quitAYearAgo_onlyYear1() async {
        let h = await harness(Self.quitProfile(hoursAgo: 8761))
        #expect(h.vm.celebration?.milestone == .year1)
        h.vm.dismissCelebration()
        h.clock.send(Self.now.addingTimeInterval(60))
        #expect(h.vm.celebration == nil)
    }

    @Test func celebration_restart_celebratesDay1Again_withRepeat() async {
        let memory = Self.freshMemory()
        let old = Self.quitProfile(hoursAgo: 200)
        memory.markCelebrated(.week1, for: old.streakStart!)
        let restarted = Self.quitProfile(hoursAgo: 25, accrualHoursAgo: 200)
        let h = await harness(restarted, memory: memory)
        #expect(h.vm.celebration?.milestone == .day1)
        #expect(h.vm.celebration?.isRepeat == true)
    }

    @Test func celebration_week1_noStaleFact() async {
        let h = await harness(Self.quitProfile(hoursAgo: 170))
        #expect(h.vm.celebration?.milestone == .week1)
        #expect(h.vm.celebration?.fact == nil)
    }

    @Test func celebration_day1_noFactFromTheFuture() async {
        let h = await harness(Self.quitProfile(hoursAgo: 25))
        #expect(h.vm.celebration?.fact?.contains("After 12 hours") == true)
    }

    @Test func celebration_year1_yearFact() async {
        let h = await harness(Self.quitProfile(hoursAgo: 8761))
        #expect(h.vm.celebration?.fact?.contains("After 1 year") == true)
    }

    @Test func celebration_preparing_none() async {
        let h = await harness(Self.preparingProfile(quitIn: 3))
        #expect(h.vm.celebration == nil)
    }

    @Test func celebration_notDismissed_staysPending() async {
        let memory = Self.freshMemory()
        let profile = Self.quitProfile(hoursAgo: 80)
        let first = await harness(profile, memory: memory)
        #expect(first.vm.celebration?.milestone == .day3)
        let second = await harness(profile, memory: memory)
        #expect(second.vm.celebration?.milestone == .day3)
    }

    @Test func milestoneRows_followTheClock() async {
        let h = await harness(Self.quitProfile(hoursAgo: 23))
        #expect(h.vm.milestoneRows.first?.state == .next(Self.now.addingTimeInterval(3600)))
        h.clock.send(Self.now.addingTimeInterval(3660))
        #expect(h.vm.milestoneRows.first?.state == .reached(Self.now.addingTimeInterval(3600)))
        #expect(h.vm.nextMilestone?.milestone == .day3)
    }

    @Test func weekStreak_showsAfterTheFirstWeek() async {
        let early = await harness(Self.quitProfile(hoursAgo: 100))
        #expect(early.vm.weekStreak == nil)
        let h = await harness(Self.quitProfile(hoursAgo: 15 * 24 + 1))
        #expect(h.vm.weekStreak?.weeks == 2)
        #expect(h.vm.weekStreak?.daysIntoNextWeek == 1)
    }

    @Test func medalProgress_isTheShareFromTheLastMedalToTheNext() async {
        // 12 days: past 1 week (168 h), on the way to 2 weeks (336 h).
        let h = await harness(Self.quitProfile(hoursAgo: 12 * 24))
        let progress = try? #require(h.vm.medalProgress)
        #expect(abs((progress ?? 0) - 120.0 / 168.0) < 0.001)
        let first = await harness(Self.quitProfile(hoursAgo: 12))
        #expect(abs((first.vm.medalProgress ?? 0) - 0.5) < 0.001)
    }

    @Test func medalProgress_nilWhilePreparing() async {
        let h = await harness(QuitProfile(
            phase: .preparing(quitDate: Self.now.addingTimeInterval(3 * 86_400)), streakStart: nil,
            cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 7, currencyCode: "EUR"))
        #expect(h.vm.medalProgress == nil)
    }

    @Test func weekStreak_nilWhilePreparing() async {
        let h = await harness(QuitProfile(
            phase: .preparing(quitDate: Self.now.addingTimeInterval(3 * 86_400)), streakStart: nil,
            cigarettesPerDay: 20, cigarettesPerPack: 20, packPrice: 7, currencyCode: "EUR"))
        #expect(h.vm.weekStreak == nil)
    }

    @Test func openMilestones_routes() async {
        let h = await harness(Self.quitProfile())
        h.vm.openMilestones()
        #expect(h.recorder.routes == [.milestones])
    }

    // MARK: - The card by time of day

    /// `now` is 12:00 UTC; these are hours of the same day.
    static func at(_ hour: Double) -> Date { calendar.startOfDay(for: now).addingTimeInterval(hour * 3600) }

    @Test func dayCard_morning_showsTheMessage() async {
        let h = await harness(Self.quitProfile(), nowProvider: { Self.at(9) })
        #expect(h.vm.dayCard == .message)
    }

    @Test func dayCard_afterMidnight_stillTheMessage() async {
        let h = await harness(Self.quitProfile(), nowProvider: { Self.at(1) })
        #expect(h.vm.dayCard == .message)
    }

    @Test func dayCard_afternoon_showsTodaysTip() async {
        let profile = Self.quitProfile()
        let h = await harness(profile, nowProvider: { Self.at(14) })
        let dayNumber = Self.calendar.ordinality(of: .day, in: .era, for: Self.now) ?? 0
        let triggers = Trigger.top(chosen: profile.triggers, smokeLog: [], slips: [])
        let tip = Self.catalog.dailyTip(dayNumber: dayNumber, triggers: triggers, beforeQuit: false, language: .en)
        #expect(tip != nil)
        #expect(h.vm.dayCard == .tip(tip ?? ""))
    }

    @Test func dayCard_evening_withoutCheckIn_asksForOne() async {
        let h = await harness(Self.quitProfile(), nowProvider: { Self.at(20) })
        #expect(h.vm.dayCard == .checkIn)
        h.vm.openCheckIn()
        #expect(h.recorder.checkInsOpened == 1)
    }

    @Test func dayCard_evening_afterCheckIn_closesTheDay() async {
        let store = InMemoryStore(profile: Self.quitProfile())
        await store.add(CheckIn(id: UUID(), date: Self.at(19), text: "Good day", reply: nil))
        let h = await harness(Self.quitProfile(), store: store, nowProvider: { Self.at(20) })
        guard case .checkedIn(let text) = h.vm.dayCard else {
            Issue.record("Expected the closing line, got \(h.vm.dayCard)")
            return
        }
        #expect((0..<Self.catalog.fallbackCount(.eveningGood, language: .en))
            .map { Self.catalog.fallback(.eveningGood, language: .en, index: $0) }.contains(text))
    }

    @Test func dayCard_yesterdaysCheckIn_doesNotCount() async {
        let store = InMemoryStore(profile: Self.quitProfile())
        await store.add(CheckIn(id: UUID(), date: Self.at(19 - 24), text: "Yesterday", reply: nil))
        let h = await harness(Self.quitProfile(), store: store, nowProvider: { Self.at(20) })
        #expect(h.vm.dayCard == .checkIn)
    }

    @Test func dayCard_checkInSavedLater_isPickedUpOnRefresh() async {
        let store = InMemoryStore(profile: Self.quitProfile())
        let h = await harness(Self.quitProfile(), store: store, nowProvider: { Self.at(20) })
        #expect(h.vm.dayCard == .checkIn)
        await store.add(CheckIn(id: UUID(), date: Self.at(20), text: "Done", reply: nil))
        await h.vm.refreshCheckIns()
        if case .checkedIn = h.vm.dayCard {} else { Issue.record("Expected the closing line, got \(h.vm.dayCard)") }
    }

    @Test func dayCard_followsTheClock() async {
        let h = await harness(Self.quitProfile(), nowProvider: { Self.at(11.5) })
        #expect(h.vm.dayCard == .message)
        h.clock.send(Self.at(12))
        if case .tip = h.vm.dayCard {} else { Issue.record("Expected the tip, got \(h.vm.dayCard)") }
        h.clock.send(Self.at(18))
        #expect(h.vm.dayCard == .checkIn)
    }

    @Test func dayCard_beforeTheQuitDate_tipsFitThePreparation() async {
        let h = await harness(Self.preparingProfile(quitIn: 5), nowProvider: { Self.at(14) })
        let dayNumber = Self.calendar.ordinality(of: .day, in: .era, for: Self.now) ?? 0
        let tip = Self.catalog.dailyTip(dayNumber: dayNumber, triggers: [], beforeQuit: true, language: .en)
        #expect(h.vm.dayCard == .tip(tip ?? ""))
    }

    /// The morning refresh saved a new message for today after Home loaded: Home shows it without a restart.
    @Test func messageSavedForToday_reloadsTheCard() async {
        let h = await harness(Self.quitProfile())
        let saved = PassthroughSubject<Date, Never>()
        h.vm.bind(messagesSaved: saved.eraseToAnyPublisher())
        h.messages.text = "A fresh message from the coach."
        saved.send(Self.calendar.startOfDay(for: Self.now))
        await h.vm.waitForMessage()
        #expect(h.vm.todayMessage?.text == "A fresh message from the coach.")
        #expect(h.messages.calls.last?.1 == true)
    }

    @Test func messageSavedForAnotherDay_isIgnored() async {
        let h = await harness(Self.quitProfile())
        let saved = PassthroughSubject<Date, Never>()
        h.vm.bind(messagesSaved: saved.eraseToAnyPublisher())
        let before = h.messages.calls.count
        saved.send(Self.calendar.startOfDay(for: Self.now.addingTimeInterval(Self.day)))
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == before)
    }

    @Test func tick_updatesSnapshot() async {
        let h = await harness(Self.quitProfile())
        #expect(h.vm.snapshot.daysSmokeFree == 10)
        h.clock.send(Self.now.addingTimeInterval(2 * Self.day))
        #expect(h.vm.snapshot.daysSmokeFree == 12)
        #expect(h.vm.nextFact != nil)
    }

    @Test func homeViewModel_publishesMilestoneProgress() async throws {
        let h = await harness(Self.quitProfile())
        let expected = ContentCatalog().milestoneProgress(afterHours: h.vm.snapshot.hoursSmokeFree)
        #expect(h.vm.milestoneProgress == expected)
        #expect(h.vm.milestoneProgress != nil)
        h.clock.send(Self.now.addingTimeInterval(2 * Self.day))
        #expect(h.vm.milestoneProgress == ContentCatalog().milestoneProgress(afterHours: h.vm.snapshot.hoursSmokeFree))
    }

    @Test func logSlip_restartMode_resetsDays_keepsMoney() async throws {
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

    @Test func logSlip_continueMode_keepsDays() async throws {
        let h = await harness(Self.quitProfile(mode: .continueAndLog))
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        #expect(h.vm.snapshot.daysSmokeFree == 10)
        #expect(try await h.store.slips().count == 1)
    }

    @Test func logSlip_validatesInput() async throws {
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

    @Test func setNewQuitDate_switchesToPreparing() async throws {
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

    // MARK: Fix round 1

    @Test func home_withNeverFinishingMessage_stillShowsSnapshotAndSOS() async {
        let recorder = Recorder()
        let store = InMemoryStore(profile: Self.quitProfile())
        let vm = HomeViewModel(
            profile: Self.quitProfile(), profiles: store, journal: store, catalog: Self.catalog, language: .en,
            todayMessage: { _, _ in
                try? await Task.sleep(for: .seconds(3600))
                return nil
            },
            now: { Self.now }, calendar: Self.calendar,
            onRoute: { recorder.routes.append($0) }, onProfileChange: { _ in }, milestones: Self.freshMemory()
        )
        #expect(vm.snapshot.daysSmokeFree == 10)
        vm.openSOS()
        #expect(recorder.routes == [.sos])
        await vm.load()  // returns without waiting for the message
        #expect(vm.todayMessage == nil)
        #expect(vm.snapshot.daysSmokeFree == 10)
    }

    @Test func homeLoader_profileLoadError_setsFailed_thenRetryRecovers() async throws {
        let store = FlakyProfileStore(profile: Self.quitProfile(), loadFailures: 1)
        let loader = HomeLoader(profiles: store) { profile in
            HomeViewModel(
                profile: profile, profiles: store, journal: InMemoryStore(), catalog: Self.catalog, language: .en,
                todayMessage: { _, _ in nil }, now: { Self.now }, calendar: Self.calendar,
                onRoute: { _ in }, onProfileChange: { _ in }, milestones: Self.freshMemory()
            )
        }
        await loader.load()
        guard case .failed = loader.state else { Issue.record("expected failed"); return }
        await loader.load()
        #expect(loader.viewModel != nil)
    }

    @Test func homeLoader_missingProfile_isFailed() async {
        let store = InMemoryStore()
        let loader = HomeLoader(profiles: store) { _ in fatalError("unused") }
        await loader.load()
        guard case .failed = loader.state else { Issue.record("expected failed"); return }
    }

    @Test func logSlip_profileSaveFailsOnce_retryStoresExactlyOneSlip() async throws {
        let store = FlakyProfileStore(profile: Self.quitProfile(), saveFailures: 1)
        let h = await harness(Self.quitProfile(), store: store)
        #expect(await h.vm.logSlip(cigarettes: 2, trigger: nil) == false)
        #expect(await h.vm.logSlip(cigarettes: 2, trigger: nil) == true)
        let slips = try await store.slips()
        #expect(slips.count == 1)
        // a later, separate slip is a new one
        #expect(await h.vm.logSlip(cigarettes: 1, trigger: nil) == true)
        #expect(try await store.slips().count == 2)
    }

    @Test func logSlip_editedRetry_storesOneSlipWithNewValues() async throws {
        let store = FlakyProfileStore(profile: Self.quitProfile(), saveFailures: 1)
        let h = await harness(Self.quitProfile(), store: store)
        #expect(await h.vm.logSlip(cigarettes: 2, trigger: nil) == false)
        #expect(await h.vm.logSlip(cigarettes: 5, trigger: .coffee) == true)
        let slips = try await store.slips()
        #expect(slips.count == 1)
        #expect(slips.first?.cigarettes == 5)
        #expect(slips.first?.trigger == .coffee)
    }

    @Test func logSlip_abandonedPending_thenDifferentSlip_onlyNewStored() async throws {
        let store = FlakyProfileStore(profile: Self.quitProfile(), saveFailures: 1)
        let h = await harness(Self.quitProfile(), store: store)
        #expect(await h.vm.logSlip(cigarettes: 2, trigger: nil) == false)
        #expect(await h.vm.discardPendingSlip())
        #expect(try await store.slips().isEmpty)
        #expect(await h.vm.logSlip(cigarettes: 3, trigger: .stress) == true)
        let slips = try await store.slips()
        #expect(slips.map(\.cigarettes) == [3])
    }

    @Test func discardPendingSlip_midFlight_isNoOp_slipStaysStored() async throws {
        let store = GatedProfileStore(profile: Self.quitProfile())
        let h = await harness(Self.quitProfile(), store: store)
        let vm = h.vm
        let logging = Task { await vm.logSlip(cigarettes: 2, trigger: nil) }
        await store.waitUntilSaveStarted()
        #expect(try await store.slips().count == 1)
        #expect(await vm.discardPendingSlip())  // sheet dismissed while saving
        await store.openGate()
        #expect(await logging.value == true)
        #expect(try await store.slips().count == 1)
        #expect(vm.snapshot.daysSmokeFree == 0)
        // pending cleared: a later discard changes nothing
        #expect(await vm.discardPendingSlip())
        #expect(try await store.slips().count == 1)
    }

    @Test func discardPendingSlip_afterFailedSave_removesSlip() async throws {
        let store = FlakyProfileStore(profile: Self.quitProfile(), saveFailures: 1)
        let h = await harness(Self.quitProfile(), store: store)
        #expect(await h.vm.logSlip(cigarettes: 2, trigger: nil) == false)
        #expect(await h.vm.discardPendingSlip())
        #expect(try await store.slips().isEmpty)
    }

    @Test func message_reloadsAfterSlipAndNewQuitDate_withoutStored() async {
        let h = await harness(Self.quitProfile())
        #expect(h.messages.calls.count == 1)
        #expect(h.messages.calls[0].useStored)
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == 2)
        #expect(h.messages.calls[1].useStored == false)
        await h.vm.setNewQuitDate(Self.now.addingTimeInterval(2 * Self.day))
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == 3)
        #expect(h.messages.calls[2].useStored == false)
    }

    @Test func message_reloadsWhenTickCrossesIntoNewDay() async {
        let h = await harness(Self.quitProfile())
        h.clock.send(Self.now.addingTimeInterval(3600))
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == 1, "same day: no reload")
        h.clock.send(Self.now.addingTimeInterval(Self.day))
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == 2)
        #expect(h.messages.calls[1].useStored)
    }

    @Test func message_reloadsOnPhaseFlip() async {
        let h = await harness(Self.preparingProfile(quitIn: 1))
        let quitDay = Self.calendar.startOfDay(for: Self.now.addingTimeInterval(Self.day))
        h.clock.send(quitDay)
        await h.vm.waitForMessage()
        #expect(h.messages.calls.count == 2)
        #expect(h.messages.calls[1].useStored == false)
    }

    @Test func setNewQuitDate_today_startsStreakNow_noMilestoneReached() async {
        let h = await harness(Self.quitProfile())
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        #expect(await h.vm.setNewQuitDate(Self.now))
        #expect(h.vm.profile.phase == .quit)
        #expect(h.vm.profile.streakStart == Self.now)
        #expect(h.vm.snapshot.hoursSmokeFree < 0.01)
        #expect(Self.catalog.fact(forHours: h.vm.snapshot.hoursSmokeFree, language: .en) == nil)
        #expect(h.recorder.profiles.last?.phase == .quit)
    }

    // MARK: - Profile changes from Settings

    @Test func profileChanges_reachHome_relapseModeAndCurrency() async {
        let h = await harness(Self.quitProfile(mode: .restart))
        let changes = PassthroughSubject<QuitProfile, Never>()
        h.vm.bind(profileChanges: changes.eraseToAnyPublisher())
        var updated = Self.quitProfile(mode: .continueAndLog)
        updated.currencyCode = "USD"
        changes.send(updated)
        #expect(h.vm.profile.relapseMode == .continueAndLog)
        #expect(h.vm.profile.currencyCode == "USD")
        // Receiving a change never announces it again.
        #expect(h.recorder.profiles.isEmpty)
    }

    @Test func profileChanges_nextSlipHonoursTheNewMode() async {
        let h = await harness(Self.quitProfile(mode: .restart))
        let changes = PassthroughSubject<QuitProfile, Never>()
        h.vm.bind(profileChanges: changes.eraseToAnyPublisher())
        let before = h.vm.profile.streakStart
        changes.send(Self.quitProfile(mode: .continueAndLog))
        await h.vm.logSlip(cigarettes: 1, trigger: nil)
        #expect(h.vm.profile.streakStart == before)
    }

    @Test func profileChanges_newQuitDate_reloadsTheMessage() async {
        let h = await harness(Self.quitProfile())
        let changes = PassthroughSubject<QuitProfile, Never>()
        h.vm.bind(profileChanges: changes.eraseToAnyPublisher())
        let calls = h.messages.calls.count
        changes.send(Self.preparingProfile(quitIn: 5))
        await h.vm.waitForMessage()
        #expect(h.vm.isPreparing)
        #expect(h.vm.daysUntilQuit == 5)
        #expect(h.messages.calls.count == calls + 1)
        #expect(h.messages.calls.last?.useStored == false)
    }
}

/// Profile store that fails its first `loadFailures` loads and `saveFailures` saves; the journal part
/// is a plain in-memory one.
actor FlakyProfileStore: ProfileStore, JournalStore {
    struct Failure: Error {}
    private var profile: QuitProfile?
    private var loadFailures: Int
    private var saveFailures: Int
    private let journal = InMemoryStore()
    init(profile: QuitProfile?, loadFailures: Int = 0, saveFailures: Int = 0) {
        self.profile = profile
        self.loadFailures = loadFailures
        self.saveFailures = saveFailures
    }
    func load() throws -> QuitProfile? {
        if loadFailures > 0 { loadFailures -= 1; throw Failure() }
        return profile
    }
    func save(_ profile: QuitProfile) throws {
        if saveFailures > 0 { saveFailures -= 1; throw Failure() }
        self.profile = profile
    }
    func slips() async throws -> [Slip] { try await journal.slips() }
    func add(_ slip: Slip) async throws { await journal.add(slip) }
    func remove(slipID: UUID) async throws { await journal.remove(slipID: slipID) }
    func checkIns() async throws -> [CheckIn] { await journal.checkIns() }
    func add(_ checkIn: CheckIn) async throws { await journal.add(checkIn) }
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) async throws { await journal.replaceCheckIns(on: day, with: checkIn) }
    func smokeLog() async throws -> [SmokeLogEntry] { await journal.smokeLog() }
    func add(_ entry: SmokeLogEntry) async throws { await journal.add(entry) }
}

/// Profile store whose `save` suspends until `openGate()`; the journal part is in memory.
actor GatedProfileStore: ProfileStore, JournalStore {
    private var profile: QuitProfile?
    private let journal = InMemoryStore()
    private var saveStarted = false
    private var gateOpen = false
    private var saveWaiters: [CheckedContinuation<Void, Never>] = []
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    init(profile: QuitProfile?) { self.profile = profile }
    func load() -> QuitProfile? { profile }
    func save(_ profile: QuitProfile) async {
        saveStarted = true
        for waiter in startWaiters { waiter.resume() }
        startWaiters = []
        if !gateOpen { await withCheckedContinuation { saveWaiters.append($0) } }
        self.profile = profile
    }
    func waitUntilSaveStarted() async {
        if saveStarted { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }
    func openGate() {
        gateOpen = true
        for waiter in saveWaiters { waiter.resume() }
        saveWaiters = []
    }
    func slips() async throws -> [Slip] { await journal.slips() }
    func add(_ slip: Slip) async throws { await journal.add(slip) }
    func remove(slipID: UUID) async throws { await journal.remove(slipID: slipID) }
    func checkIns() async throws -> [CheckIn] { await journal.checkIns() }
    func add(_ checkIn: CheckIn) async throws { await journal.add(checkIn) }
    func replaceCheckIns(on day: DateInterval, with checkIn: CheckIn) async throws { await journal.replaceCheckIns(on: day, with: checkIn) }
    func smokeLog() async throws -> [SmokeLogEntry] { await journal.smokeLog() }
    func add(_ entry: SmokeLogEntry) async throws { await journal.add(entry) }
}
