import Testing
import Foundation
import Combine
import Synchronization
@testable import Unlit

@MainActor
struct MorningMessageSchedulerTests {
    static let catalog = ContentCatalog()
    nonisolated static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()
    /// 2026-12-03 06:00 UTC, before the 08:00 slot, so today's slot is the first of the seven.
    nonisolated static let now = Date(timeIntervalSince1970: 1_796_277_600)

    static func quitProfile(streakStart: Date, reasons: [String] = ["my daughter"]) -> QuitProfile {
        QuitProfile(
            phase: .quit, streakStart: streakStart, cigarettesPerDay: 20, cigarettesPerPack: 20,
            packPrice: 6, currencyCode: "EUR", reasons: reasons, savingsAccrualStart: streakStart
        )
    }

    struct Harness {
        let scheduler: MorningMessageScheduler
        let center: FakeNotificationCenter
        let store: InMemoryStore
        let model: ScriptedCoachModel?
        let coach: CoachService
        let defaults: UserDefaults
    }

    func harness(
        profile: QuitProfile?,
        model: ScriptedCoachModel?,
        authorized: Bool = true,
        debounceInterval: DispatchQueue.SchedulerTimeType.Stride = .seconds(1)
    ) -> Harness {
        let store = InMemoryStore(profile: profile)
        let center = FakeNotificationCenter(authorized: authorized)
        let coach = CoachService(
            model: model, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE"
        )
        let defaults = UserDefaults(suiteName: "scheduler-tests-\(UUID().uuidString)")!
        let scheduler = MorningMessageScheduler(
            coach: coach, profiles: store, journal: store, messages: store, notifications: center,
            catalog: Self.catalog, language: .en, calendar: Self.calendar, defaults: defaults,
            clock: { Self.now }, debounceScheduler: DispatchQueue.main, debounceInterval: debounceInterval
        )
        return Harness(scheduler: scheduler, center: center, store: store, model: model, coach: coach, defaults: defaults)
    }

    let aiTokens = ["Good morning. ", "Keep going today."]

    // MARK: - Final review I-5: background cancellation

    /// The app goes to the background mid-batch: the refresh stops, every message finished so far is
    /// stored as AI text, and the next foreground refresh keeps them instead of starting over.
    @Test func backgroundCancel_midBatch_keepsFinishedMessages_andNextRefreshReusesThem() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens, tokenDelay: .milliseconds(40))
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let refresh = Task { await h.scheduler.refresh(now: Self.now) }
        for _ in 0..<400 where model.streamCalls < 3 { try await Task.sleep(for: .milliseconds(5)) }
        h.coach.suspend()
        h.scheduler.cancelRefresh()
        await refresh.value
        let callsBefore = model.streamCalls
        let ai = try await h.store.messages(from: .distantPast, to: .distantFuture).filter(\.isAIGenerated)
        #expect(ai.count >= 2 && ai.count < 7, "finished days stored: \(ai.count)")
        #expect(ai.allSatisfy { $0.text == "Good morning. Keep going today." })

        h.coach.resume()
        await h.scheduler.refresh(now: Self.now)
        let all = try await h.store.messages(from: .distantPast, to: .distantFuture)
        #expect(all.count == 7)
        #expect(all.allSatisfy { $0.isAIGenerated })
        // Only the missing days were generated again.
        #expect(model.streamCalls - callsBefore == 7 - ai.count)
        #expect(h.center.items.count == 7)
    }

    /// A refresh cut short (the app goes to the background, or is killed while the model loads)
    /// still leaves 7 notifications: they are scheduled before any AI text is generated.
    @Test func backgroundCancel_midBatch_still7Notifications_finishedOnesWithAIText() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens, tokenDelay: .milliseconds(40))
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let refresh = Task { await h.scheduler.refresh(now: Self.now) }
        for _ in 0..<400 where model.streamCalls < 3 { try await Task.sleep(for: .milliseconds(5)) }
        h.coach.suspend()
        h.scheduler.cancelRefresh()
        await refresh.value
        let items = h.center.items
        #expect(items.count == 7)
        #expect(items.allSatisfy { !$0.body.isEmpty && !$0.body.contains("{") })
        let ai = try await h.store.messages(from: .distantPast, to: .distantFuture).filter(\.isAIGenerated)
        #expect(items.filter { $0.body == "Good morning. Keep going today." }.count == ai.count)
    }

    @Test func notificationsScheduled_beforeTheModelLoads() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens, loadDelay: .seconds(30))
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let refresh = Task { await h.scheduler.refresh(now: Self.now) }
        for _ in 0..<400 where h.center.items.count < 7 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(h.center.items.count == 7)
        #expect(model.streamCalls == 0)
        h.coach.suspend()
        h.scheduler.cancelRefresh()
        refresh.cancel()
        await refresh.value
    }

    // MARK: - Daily tips

    @Test func everyMorning_carriesTheDaysTip_inTemplateAndPrompt() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        try await h.store.add(SmokeLogEntry(id: UUID(), date: Self.now.addingTimeInterval(-9 * 86400), trigger: .coffee))
        await h.scheduler.refresh(now: Self.now, allowAI: false)
        let templates = h.center.items.map(\.body)
        #expect(templates.count == 7)
        #expect(templates.filter { $0.localizedCaseInsensitiveContains("coffee") }.count >= 3)
        #expect(templates.filter { $0.contains("Today's small challenge") }.count >= 3)

        await h.scheduler.refresh(now: Self.now)
        #expect(model.lastUser?.contains("Today's tip") == true)
    }

    @Test func triggersPickedInOnboarding_shapeTheTips_withoutAnyLog() async throws {
        var profile = Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400))
        profile.triggers = [.driving]
        let h = harness(profile: profile, model: nil)
        await h.scheduler.refresh(now: Self.now)
        let bodies = h.center.items.map(\.body)
        #expect(bodies.filter { $0.contains("car") || $0.contains("drive") || $0.contains("Driving") }.count >= 3)
    }

    @Test func countdown_carriesATipThatFitsBeforeQuitting() async throws {
        let quitDate = Self.now.addingTimeInterval(10 * 86400)
        let profile = QuitProfile(
            phase: .preparing(quitDate: quitDate), streakStart: quitDate, cigarettesPerDay: 20, cigarettesPerPack: 20,
            packPrice: 6, currencyCode: "EUR", reasons: ["my daughter"], savingsAccrualStart: quitDate
        )
        let h = harness(profile: profile, model: nil)
        try await h.store.add(SmokeLogEntry(id: UUID(), date: Self.now, trigger: .stress))
        await h.scheduler.refresh(now: Self.now)
        let bodies = h.center.items.map(\.body)
        #expect(bodies.count == 7)
        #expect(bodies.filter { $0.localizedCaseInsensitiveContains("stress") }.count >= 3)
        #expect(!bodies.contains { $0.contains("since you quit") || $0.contains("money you save") })
    }

    @Test func disabled_refreshRemovesAndSchedulesNothing() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.count == 7)
        h.scheduler.isEnabled = { false }
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.isEmpty)
        let streamsBefore = model.streamCalls
        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == streamsBefore)
    }

    @Test func suspendedCoach_refreshNeverStreams() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        h.coach.suspend()
        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == 0)
        #expect(h.center.items.count == 7)
    }

    /// M-9: a refresh never shows the system permission prompt.
    @Test func refresh_neverRequestsAuthorization() async {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: nil)
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.authorizationCalls == 0)
        #expect(h.center.items.count == 7)
    }

    // MARK: - Brief tests

    @Test func refresh_schedules7Notifications() async throws {
        let h = harness(
            profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)),
            model: ScriptedCoachModel(tokens: aiTokens)
        )
        await h.scheduler.refresh(now: Self.now)
        let items = h.center.items
        #expect(items.count == 7)
        #expect(Set(items.map(\.id)).count == 7)
        #expect(items.allSatisfy { $0.at.hour == 8 && $0.at.minute == 0 })
        #expect(items.map(\.at.day) == [3, 4, 5, 6, 7, 8, 9])
        #expect(items.allSatisfy { $0.body == "Good morning. Keep going today." })
        #expect(items.allSatisfy { $0.title == "Unlit" })
        let stored = try await h.store.messages(from: .distantPast, to: .distantFuture)
        #expect(stored.count == 7)
        #expect(stored.allSatisfy { $0.isAIGenerated })
    }

    @Test func aiFailure_usesTemplate_stillSchedules7() async throws {
        let model = ScriptedCoachModel(tokens: ["x"], failAfter: 0)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.count == 7)
        #expect(h.center.items.allSatisfy { !$0.body.isEmpty && !$0.body.contains("{") })
        let stored = try await h.store.messages(from: .distantPast, to: .distantFuture)
        #expect(stored.count == 7)
        #expect(stored.allSatisfy { !$0.isAIGenerated })
    }

    @Test func noModel_usesTemplate_stillSchedules7() async {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: nil)
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.count == 7)
    }

    @Test func notificationsDenied_todayMessageStillAvailable() async {
        let h = harness(
            profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)),
            model: ScriptedCoachModel(tokens: aiTokens), authorized: false
        )
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.isEmpty)
        let message = await h.scheduler.todayMessage(now: Self.now)
        #expect(!message.text.isEmpty)
        #expect(message.date == Self.calendar.startOfDay(for: Self.now))
    }

    @Test func todayMessage_withoutAI_neverCallsModel_andIsNotStored() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let message = await h.scheduler.todayMessage(now: Self.now, allowAI: false)
        #expect(!message.text.isEmpty)
        #expect(model.streamCalls == 0)
        let today = Self.calendar.startOfDay(for: Self.now)
        #expect(try await h.store.messages(from: today, to: today).isEmpty)
    }

    @Test func profileChange_regeneratesFuture() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let start = Self.now.addingTimeInterval(-3 * 86400)
        let h = harness(profile: Self.quitProfile(streakStart: start), model: model)
        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == 7)

        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == 7, "existing AI messages are not regenerated")

        try await h.store.save(Self.quitProfile(streakStart: start, reasons: ["my health"]))
        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == 14, "a changed profile regenerates all seven days")
    }

    /// A foreground refresh never loads the model itself (that stuttered the app): templates until SOS
    /// or the check-in has loaded it.
    @Test func foregroundRefresh_coldModel_neverLoadsIt() async throws {
        let model = ScriptedCoachModel(tokens: ["Good morning."])
        let h = harness(
            profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)),
            model: model, debounceInterval: .milliseconds(20))
        let foreground = PassthroughSubject<Void, Never>()
        h.scheduler.bindAutoRefresh(foreground: foreground.eraseToAnyPublisher(), profileChanges: Empty().eraseToAnyPublisher())
        foreground.send()
        while h.center.removeAllCalls == 0 { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(model.loadCalls == 0)
        #expect(h.center.items.count == 7)
    }

    @Test func foregroundRefresh_warmModel_writesAIMessages() async throws {
        let model = ScriptedCoachModel(tokens: ["Good morning."])
        let h = harness(
            profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)),
            model: model, debounceInterval: .milliseconds(20))
        await h.coach.prepare()
        let afterWarmUp = model.streamCalls
        let foreground = PassthroughSubject<Void, Never>()
        h.scheduler.bindAutoRefresh(foreground: foreground.eraseToAnyPublisher(), profileChanges: Empty().eraseToAnyPublisher())
        foreground.send()
        for _ in 0..<200 where model.streamCalls < afterWarmUp + 7 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.streamCalls == afterWarmUp + 7)
    }

    @Test func foregroundAndProfileBurst_debouncedToOneRefresh() async throws {
        let h = harness(
            profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)),
            model: nil, debounceInterval: .milliseconds(50)
        )
        let foreground = PassthroughSubject<Void, Never>()
        let profileChanges = PassthroughSubject<QuitProfile, Never>()
        h.scheduler.bindAutoRefresh(
            foreground: foreground.eraseToAnyPublisher(), profileChanges: profileChanges.eraseToAnyPublisher()
        )
        foreground.send()
        profileChanges.send(Self.quitProfile(streakStart: Self.now))
        while h.center.removeAllCalls == 0 { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(h.center.removeAllCalls == 1)
        #expect(h.center.items.count == 7)
    }

    // MARK: - Rulings and rules

    @Test func emptyFact_dropsFactSentence_inTemplateAndPrompt() async {
        // 5 minutes smoke-free: before the first recovery fact.
        let profile = Self.quitProfile(streakStart: Self.now.addingTimeInterval(-300))
        #expect(Self.catalog.fact(forHours: 5.0 / 60, language: .en) == nil)

        let template = harness(profile: profile, model: nil)
        let message = await template.scheduler.todayMessage(now: Self.now)
        #expect(!message.text.contains("{"), "\(message.text)")
        #expect(!message.text.contains(" ."), "\(message.text)")
        #expect(!message.text.contains("  "), "\(message.text)")
        #expect(!message.text.contains(": ."), "\(message.text)")
        #expect(message.text.hasSuffix(".") || message.text.hasSuffix("!"), "\(message.text)")

        let model = ScriptedCoachModel(tokens: aiTokens)
        let ai = harness(profile: profile, model: model)
        _ = await ai.scheduler.todayMessage(now: Self.now)
        #expect(model.lastUser?.contains("recovery fact") == false)
        #expect(model.lastUser?.contains("Today:") == false)
    }

    /// A fact is mentioned only on the first morning after it is reached, not every day until the next.
    @Test func fact_onlyOnTheFirstMorningAfterReachingIt() async {
        let fresh = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-80 * 3600)), model: nil)
        #expect(await fresh.scheduler.todayMessage(now: Self.now).text.contains("bronchial"))
        let stale = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-12 * 86400)), model: nil)
        let text = await stale.scheduler.todayMessage(now: Self.now).text
        #expect(!text.contains("bronchial"), "\(text)")
        #expect(!text.contains("{"), "\(text)")
    }

    /// Messages saved under older message rules (here: a fact repeated for days) are made again, even
    /// though the profile did not change.
    @Test func olderRules_storedMessagesAreRemade() async throws {
        let profile = Self.quitProfile(streakStart: Self.now.addingTimeInterval(-10 * 86400))
        let h = harness(profile: profile, model: ScriptedCoachModel(tokens: aiTokens))
        await h.scheduler.refresh(now: Self.now)
        let today = Self.calendar.startOfDay(for: Self.now)
        try await h.store.replaceMessages([MorningMessage(
            date: today, text: "After seventy two hours your breathing becomes easier.", isAIGenerated: true)])
        let current = try #require(h.defaults.string(forKey: "MorningMessageScheduler.fingerprint"))
        h.defaults.set(String(current.split(separator: "|rules:").first ?? ""), forKey: "MorningMessageScheduler.fingerprint")

        await h.scheduler.refresh(now: Self.now)
        let text = await h.scheduler.todayMessage(now: Self.now).text
        #expect(!text.contains("seventy two"), "\(text)")
    }

    @Test func refresh_announcesSavedDays() async {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: ScriptedCoachModel(tokens: aiTokens))
        var days: [Date] = []
        let subscription = h.scheduler.messagesSaved.sink { days.append($0) }
        await h.scheduler.refresh(now: Self.now)
        #expect(days.contains(Self.calendar.startOfDay(for: Self.now)))
        subscription.cancel()
    }

    @Test func projection_eachDayUsesThatDaysSnapshot() async {
        let model = ScriptedCoachModel(tokens: aiTokens)
        // streak started exactly 3 days before today's start: today = day 3.
        let start = Self.calendar.startOfDay(for: Self.now).addingTimeInterval(-3 * 86400)
        let h = harness(profile: Self.quitProfile(streakStart: start), model: model)
        await h.scheduler.refresh(now: Self.now)
        let bodies = h.center.items.map(\.body)
        #expect(bodies.count == 7)
        // Fallback rendering would show the day number; use a template run for visible numbers.
        let templated = harness(profile: Self.quitProfile(streakStart: start), model: nil)
        await templated.scheduler.refresh(now: Self.now)
        let days = templated.center.items.map(\.body)
        for (offset, body) in days.enumerated() {
            #expect(body.contains("\(3 + offset)"), "\(body)")
        }
    }

    @Test func preparing_countsDownToQuitDate() async {
        let quit = Self.calendar.startOfDay(for: Self.now).addingTimeInterval(3 * 86400)
        let profile = QuitProfile(
            phase: .preparing(quitDate: quit), cigarettesPerDay: 20, cigarettesPerPack: 20,
            packPrice: 6, currencyCode: "EUR", reasons: ["my daughter"]
        )
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: profile, model: model)
        await h.scheduler.refresh(now: Self.now)
        let bodies = h.center.items.map(\.body)
        #expect(bodies.count == 7)
        #expect(bodies[0].contains("3 days"), "\(bodies[0])")
        #expect(bodies[1].contains("2 days"), "\(bodies[1])")
        #expect(bodies[2].contains("1 day"), "\(bodies[2])")
        #expect(bodies.allSatisfy { !$0.contains("{") })
        #expect(bodies[3] == "Good morning. Keep going today.", "the quit date is reached on day 4")
        #expect(model.streamCalls == 4, "countdown days are templates; AI only from the quit date on")
    }

    @Test func todayMessage_generatesWhenMissing_andReusesStored() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let first = await h.scheduler.todayMessage(now: Self.now)
        #expect(first.isAIGenerated)
        let second = await h.scheduler.todayMessage(now: Self.now)
        #expect(second == first)
        #expect(model.streamCalls == 1)
    }

    @Test func afterMorningSlot_firstNotificationIsTomorrow_andTodayIsGenerated() async throws {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: nil)
        let late = Self.now.addingTimeInterval(4 * 3600) // 10:00
        await h.scheduler.refresh(now: late)
        #expect(h.center.items.map(\.at.day) == [4, 5, 6, 7, 8, 9, 10])
        let stored = try await h.store.messages(from: .distantPast, to: .distantFuture)
        #expect(stored.count == 8, "today's message is generated too, for the Today screen")
    }

    // MARK: - Background refresh (no AI)

    @Test func backgroundRefresh_neverCallsModel_stillSchedules7() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        await h.scheduler.refresh(now: Self.now, allowAI: false)
        #expect(model.streamCalls == 0)
        #expect(model.loadCalls == 0)
        #expect(h.center.items.count == 7)
        #expect(h.center.items.allSatisfy { !$0.body.isEmpty && !$0.body.contains("{") })
    }

    @Test func backgroundRefresh_keepsStoredAIMessages_templatesForMissingDays() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        await h.scheduler.refresh(now: Self.now)
        #expect(model.streamCalls == 7)
        // A day later only the 7th day is new; the six stored AI messages are kept.
        await h.scheduler.refresh(now: Self.now.addingTimeInterval(86400), allowAI: false)
        #expect(model.streamCalls == 7)
        let bodies = h.center.items.map(\.body)
        #expect(bodies.count == 7)
        #expect(bodies.prefix(6).allSatisfy { $0 == "Good morning. Keep going today." })
        #expect(bodies[6] != "Good morning. Keep going today.", "the missing day got a template")
    }

    @Test func backgroundTask_completesExactlyOnce_whenWorkFinishes() async throws {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: nil)
        let results = Results()
        // Called off the main actor, like BGTaskScheduler's launch handler with `using: nil`.
        let scheduler = h.scheduler
        let expire = await Task.detached { scheduler.startBackgroundRefresh { results.add($0) } }.value
        while results.values.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        expire() // expiration after completion must not complete a second time
        try await Task.sleep(for: .milliseconds(50))
        #expect(results.values == [true])
        #expect(h.center.items.count == 7)
    }

    @Test func backgroundTask_expiration_completesImmediatelyAndOnce() async throws {
        let model = ScriptedCoachModel(tokens: aiTokens)
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: model)
        let results = Results()
        let scheduler = h.scheduler
        let expire = await Task.detached { scheduler.startBackgroundRefresh { results.add($0) } }.value
        expire()
        #expect(results.values == [false], "completed at expiration, without waiting for the work")
        try await Task.sleep(for: .milliseconds(200))
        #expect(results.values == [false], "work finishing later does not complete again")
        #expect(model.streamCalls == 0)
    }

    @Test func launchHandler_runsOffMainActor_withoutTrapping() async throws {
        let h = harness(profile: Self.quitProfile(streakStart: Self.now.addingTimeInterval(-3 * 86400)), model: nil)
        let task = FakeBackgroundTask()
        let scheduledNext = Results()
        let handler = h.scheduler.makeLaunchHandler { scheduledNext.add(true) }
        // Like BGTaskScheduler with `using: nil`: a background queue, no main actor. A main-actor
        // isolated closure would trap on entry here.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async {
                handler(task)
                done.resume()
            }
        }
        #expect(task.hasExpirationHandler, "set synchronously by the handler")
        while task.completions.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(task.completions == [true])
        #expect(scheduledNext.values == [true])
        #expect(h.center.items.count == 7)
    }

    @Test func invalidMorningTime_deliveryDatesTerminate_withNoSlots() {
        // `bySettingHour: 25` returns nil for every day; the search must give up, not loop forever.
        let h = harness(profile: nil, model: nil)
        h.scheduler.morningTime = DateComponents(hour: 25, minute: 0)
        #expect(h.scheduler.deliveryDates(after: Self.now).isEmpty)
        h.scheduler.morningTime = DateComponents(hour: 8, minute: 0)
        #expect(h.scheduler.deliveryDates(after: Self.now).count == 7)
    }

    @Test func noProfile_refreshSchedulesNothing_todayMessageNotEmpty() async {
        let h = harness(profile: nil, model: nil)
        await h.scheduler.refresh(now: Self.now)
        #expect(h.center.items.isEmpty)
        let message = await h.scheduler.todayMessage(now: Self.now)
        #expect(!message.text.isEmpty)
    }
}

final class Results: Sendable {
    private let lock = Mutex<[Bool]>([])
    var values: [Bool] { lock.withLock { $0 } }
    func add(_ value: Bool) { lock.withLock { $0.append(value) } }
}

final class FakeBackgroundTask: BackgroundTaskProtocol, @unchecked Sendable {
    // Test double; every access goes through `lock`.
    private let lock = NSLock()
    private var handler: (() -> Void)?
    private var recorded: [Bool] = []
    var expirationHandler: (() -> Void)? {
        get { lock.withLock { handler } }
        set { lock.withLock { handler = newValue } }
    }
    var hasExpirationHandler: Bool { lock.withLock { handler != nil } }
    var completions: [Bool] { lock.withLock { recorded } }
    func setTaskCompleted(success: Bool) { lock.withLock { recorded.append(success) } }
}
