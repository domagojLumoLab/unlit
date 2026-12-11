import Testing
import Foundation
import Combine
@testable import Unlit

@MainActor
struct SettingsViewModelTests {
    static let catalog = ContentCatalog()
    nonisolated static let calendar = HomeViewModelTests.calendar
    nonisolated static let now = HomeViewModelTests.now
    static let day: TimeInterval = 86_400

    @MainActor final class Recorder {
        var profiles: [QuitProfile] = []
        var morningTimes: [DateComponents] = []
        var routes: [MainRoute] = []
    }

    struct Harness {
        let vm: SettingsViewModel
        let store: InMemoryStore
        let center: FakeNotificationCenter
        let downloader: FakeModelDownloader
        let reminders: ReminderSettings
        let recorder: Recorder
    }

    static func harness(
        profile: QuitProfile? = HomeViewModelTests.quitProfile(),
        profiles: (any ProfileStore)? = nil,
        center: FakeNotificationCenter = FakeNotificationCenter(),
        modelState: ModelState = .ready(URL(filePath: "/tmp/model")),
        unloadModel: @escaping @MainActor () async -> Void = {},
        subscriptions: any Subscribing = FakeSubscriptionService(),
        appleIntelligence: AppleIntelligenceStatus = .unsupported,
        offersPro: Bool = true,
        testMessage: @escaping @MainActor () async -> String = { "" }
    ) async -> Harness {
        let store = InMemoryStore(profile: profile)
        let downloader = FakeModelDownloader(modelState)
        let reminders = ReminderSettings(defaults: UserDefaults(suiteName: "settings-tests-\(UUID().uuidString)")!)
        let recorder = Recorder()
        let vm = SettingsViewModel(
            profiles: profiles ?? store, journal: store, reminders: reminders,
            eveningReminder: EveningReminder(notifications: center, reminders: reminders),
            notifications: center, modelDownload: downloader,
            modelState: downloader.state,
            now: { now }, calendar: calendar,
            onMorningTimeChange: { recorder.morningTimes.append($0) },
            onRoute: { recorder.routes.append($0) },
            onProfileChange: { recorder.profiles.append($0) },
            unloadModel: unloadModel,
            subscriptions: subscriptions,
            offersPro: offersPro,
            appleIntelligence: appleIntelligence,
            testMessage: testMessage)
        await vm.load()
        return Harness(vm: vm, store: store, center: center, downloader: downloader, reminders: reminders, recorder: recorder)
    }

    // MARK: - Brief tests

    @Test func relapseModeChange_persists_andEmitsProfileChange() async throws {
        let h = await Self.harness()
        #expect(h.vm.relapseMode == .restart)
        #expect(await h.vm.setRelapseMode(.continueAndLog))
        #expect(h.vm.relapseMode == .continueAndLog)
        #expect(try await h.store.load()?.relapseMode == .continueAndLog)
        #expect(h.recorder.profiles.count == 1)
        #expect(h.recorder.profiles.first?.relapseMode == .continueAndLog)
    }

    // MARK: - Test notification (DEBUG)

    #if DEBUG
    @Test func testNotification_sendsTodaysMessage_tenSecondsLater() async throws {
        let h = await Self.harness(testMessage: { "Keep going: For my kids." })
        #expect(await h.vm.sendTestNotification())
        let item = try #require(h.center.items.first { $0.id == SettingsViewModel.testNotificationID })
        #expect(item.title == MorningMessageScheduler.notificationTitle)
        #expect(item.body == "Keep going: For my kids.")
        let fireDate = try #require(Self.calendar.date(from: item.at))
        #expect(fireDate == Self.now.addingTimeInterval(10))
    }

    @Test func testNotification_asksForPermissionFirst_andStopsIfRefused() async {
        let center = FakeNotificationCenter(authorized: false, permission: .notDetermined)
        let h = await Self.harness(center: center)
        #expect(await h.vm.sendTestNotification() == false)
        #expect(center.authorizationCalls == 1)
        #expect(center.items.allSatisfy { $0.id != SettingsViewModel.testNotificationID })
    }
    #endif

    // MARK: - Subscription

    @Test func restore_callsService_andReportsNothingFound() async {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let h = await Self.harness(subscriptions: subscriptions)
        await h.vm.restorePurchases()
        #expect(subscriptions.restoreCalls == 1)
        #expect(h.vm.restoreFoundNothing)

        subscriptions.statusAfterRestore = .active
        await h.vm.restorePurchases()
        #expect(!h.vm.restoreFoundNothing)
    }

    @Test func proOffer_followsTheStatus() async {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let h = await Self.harness(subscriptions: subscriptions)
        #expect(h.vm.showsProOffer)
        #expect(!h.vm.isSubscribed)
        subscriptions.setStatus(.active)
        #expect(!h.vm.showsProOffer)
        #expect(h.vm.isSubscribed)
    }

    /// Where the AI coach cannot run, Pro is never offered.
    @Test func proOffer_hiddenWhenTheModelDoesNotFit() async {
        let h = await Self.harness(subscriptions: FakeSubscriptionService(status: .inactive), offersPro: false)
        #expect(!h.vm.showsProOffer)
    }

    /// The coach's model is part of Pro: without it, nothing to download (a model on disk can still be deleted).
    @Test func modelDownload_needsPro() async {
        let h = await Self.harness(modelState: .notDownloaded, subscriptions: FakeSubscriptionService(status: .inactive))
        #expect(!h.vm.canDownloadModel)
        let ready = await Self.harness(subscriptions: FakeSubscriptionService(status: .inactive))
        #expect(ready.vm.canDeleteModel)
    }

    @Test func paywall_fromSettings_canBeLeft_andClosesOnPurchase() async {
        let subscriptions = FakeSubscriptionService(status: .inactive)
        let h = await Self.harness(subscriptions: subscriptions)
        var closed = 0
        let paywall = h.vm.makePaywall { closed += 1 }
        #expect(paywall.canSkip)
        await paywall.load()
        await paywall.purchase()
        #expect(closed == 1)
    }

    // MARK: - Triggers

    @Test func triggers_loadedFromProfile_toggled_persisted_andEmitProfileChange() async throws {
        let h = await Self.harness()
        var profile = try #require(try await h.store.load())
        profile.triggers = [.coffee]
        try await h.store.save(profile)
        await h.vm.load()
        #expect(h.vm.triggers == [.coffee])

        #expect(await h.vm.toggleTrigger(.driving))
        #expect(h.vm.triggers == [.coffee, .driving])
        #expect(await h.vm.toggleTrigger(.coffee))
        #expect(h.vm.triggers == [.driving])
        #expect(try await h.store.load()?.triggers == [.driving])
        #expect(h.recorder.profiles.last?.triggers == [.driving])
    }

    @Test func triggerToggle_whenSaveFails_changesNothing() async {
        let h = await Self.harness(profiles: FlakyProfileStore(profile: HomeViewModelTests.quitProfile(), saveFailures: 99))
        #expect(!(await h.vm.toggleTrigger(.stress)))
        #expect(h.vm.triggers.isEmpty)
        #expect(h.vm.saveFailed)
        #expect(h.recorder.profiles.isEmpty)
    }

    /// M-1: deleting the model also frees its memory.
    @Test func deleteModel_unloadsTheModel() async {
        let model = ScriptedCoachModel(tokens: ["ok"])
        let coach = CoachService(
            model: model, catalog: ContentCatalog(), filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        await coach.prepare()
        #expect(model.loadCalls == 1)
        let h = await Self.harness(unloadModel: { await coach.unloadModel() })
        h.vm.deleteModel()
        await h.vm.unloadTask?.value
        #expect(model.unloadCalls == 1)
        // The warm-up is retryable again: the next prepare loads the model anew.
        await coach.prepare()
        #expect(model.loadCalls == 2)
    }

    // MARK: Apple Intelligence

    @Test func appleReady_offersNoDownload() async {
        let h = await Self.harness(modelState: .notDownloaded, appleIntelligence: .ready)
        #expect(!h.vm.offersDownload)
        #expect(!h.vm.canDownloadModel)
        h.vm.downloadModel()
        #expect(h.downloader.startCalls == 0)
        #expect(h.vm.modelStatusText == String(localized: "Uses Apple Intelligence on this device."))
    }

    @Test func applePreparing_offersNoDownload() async {
        let h = await Self.harness(modelState: .notDownloaded, appleIntelligence: .preparing)
        #expect(!h.vm.offersDownload)
        h.vm.downloadModel()
        #expect(h.downloader.startCalls == 0)
    }

    @Test func appleTurnedOff_offersDownload() async {
        let h = await Self.harness(modelState: .notDownloaded, appleIntelligence: .turnedOff)
        #expect(h.vm.offersDownload)
        #expect(h.vm.canDownloadModel)
    }

    /// Review Focus 3: old Gemma files can go, but the coach on Apple's model stays loaded.
    @Test func appleReady_deleteGemmaFiles_doesNotUnloadCoach() async {
        var unloads = 0
        let h = await Self.harness(
            modelState: .ready(URL(filePath: "/tmp/model")), unloadModel: { unloads += 1 }, appleIntelligence: .ready)
        #expect(h.vm.canDeleteModel)
        h.vm.deleteModel()
        await h.vm.unloadTask?.value
        #expect(h.downloader.deleteCalls == 1)
        #expect(unloads == 0)
    }

    /// A Gemma download stopped part-way keeps its files; with Apple's coach they can still be deleted.
    @Test func appleReady_partialGemmaDownload_canDelete() async {
        for state in [ModelState.downloading(fraction: 0.4), .waitingForWiFi, .failed(.network)] {
            let h = await Self.harness(modelState: state, appleIntelligence: .ready)
            #expect(h.vm.canDeleteModel, "\(state)")
        }
        let none = await Self.harness(modelState: .notDownloaded, appleIntelligence: .ready)
        #expect(!none.vm.canDeleteModel)
    }

    @Test func milestonesToggleOff_removesNotifications() async {
        let h = await Self.harness()
        #expect(h.vm.milestonesOn)
        await h.vm.setMilestonesOn(true)
        #expect(h.center.items.contains { $0.id.hasPrefix("milestone-") })
        await h.vm.setMilestonesOn(false)
        #expect(!h.vm.milestonesOn)
        #expect(!h.reminders.milestonesOn)
        #expect(!h.center.items.contains { $0.id.hasPrefix("milestone-") })
    }

    @Test func milestonesToggleOn_schedules() async {
        let h = await Self.harness()
        h.reminders.setMilestonesOn(false)
        await h.vm.setMilestonesOn(true)
        #expect(h.reminders.milestonesOn)
        #expect(h.center.items.contains { $0.id.hasPrefix("milestone-") })
    }

    @Test func openMilestones_routes() async {
        let h = await Self.harness()
        h.vm.openMilestones()
        #expect(h.recorder.routes == [.milestones])
    }

    @Test func deleteModel_setsNotDownloaded() async {
        let h = await Self.harness(modelState: .ready(URL(filePath: "/tmp/model")))
        #expect(h.vm.modelState == .ready(URL(filePath: "/tmp/model")))
        h.vm.deleteModel()
        #expect(h.downloader.deleteCalls == 1)
        #expect(h.vm.modelState == .notDownloaded)
        #expect(h.vm.canDownloadModel)
        #expect(!h.vm.canDeleteModel)
        #expect(!h.vm.deleteFailed)
    }

    @Test func failedModel_showsASpecificMessagePerReason() async {
        let space = await Self.harness(modelState: .failed(.notEnoughSpace))
        #expect(space.vm.modelStatusText.contains("4 GB"), "\(space.vm.modelStatusText)")
        let network = await Self.harness(modelState: .failed(.network))
        let other = await Self.harness(modelState: .failed(.other))
        let texts = [space.vm.modelStatusText, network.vm.modelStatusText, other.vm.modelStatusText]
        #expect(Set(texts).count == 3, "\(texts)")
        #expect(texts.allSatisfy { !$0.isEmpty })
        #expect(space.vm.canDownloadModel && network.vm.canDownloadModel && other.vm.canDownloadModel)
    }

    // MARK: - Relapse mode

    @Test func relapseModeChange_savesTheCurrentProfile_notAStaleCopy() async throws {
        let h = await Self.harness()
        // Home logged a slip after Settings loaded its copy.
        var moved = HomeViewModelTests.quitProfile()
        moved.streakStart = Self.now.addingTimeInterval(-3600)
        try await h.store.save(moved)
        #expect(await h.vm.setRelapseMode(.continueAndLog))
        let saved = try await h.store.load()
        #expect(saved?.streakStart == moved.streakStart)
        #expect(saved?.relapseMode == .continueAndLog)
    }

    @Test func relapseModeChange_whenSaveFails_changesNothing() async {
        let h = await Self.harness(profiles: FlakyProfileStore(profile: HomeViewModelTests.quitProfile(), saveFailures: 99))
        #expect(!(await h.vm.setRelapseMode(.continueAndLog)))
        #expect(h.vm.relapseMode == .restart)
        #expect(h.vm.saveFailed)
        #expect(h.recorder.profiles.isEmpty)
    }

    // MARK: - Reminder times

    @Test func defaultTimes_are0800And2100() async {
        let h = await Self.harness()
        #expect(h.vm.morningTime == DateComponents(hour: 8, minute: 0))
        #expect(h.vm.eveningTime == DateComponents(hour: 21, minute: 0))
    }

    @Test func morningTimeChange_persists_appliesToScheduler_andEmitsProfileChange() async {
        let h = await Self.harness()
        let time = DateComponents(hour: 9, minute: 30)
        #expect(await h.vm.setMorningTime(time))
        #expect(h.vm.morningTime == time)
        #expect(h.reminders.morningTime == time)
        #expect(h.recorder.morningTimes == [time])
        #expect(h.recorder.profiles.count == 1)
        // Saved before announced: the announced profile is the stored one.
        #expect(h.recorder.profiles.first == HomeViewModelTests.quitProfile())
    }

    @Test func eveningTimeChange_persists_reschedulesOneRepeatingRequest_andEmitsProfileChange() async throws {
        let h = await Self.harness()
        try await h.center.add(id: "morning-2026-12-04", title: "Unlit", body: "Hi", at: DateComponents(hour: 8))
        #expect(await h.vm.setEveningTime(DateComponents(hour: 20, minute: 15)))
        #expect(h.reminders.eveningTime == DateComponents(hour: 20, minute: 15))
        #expect(await h.vm.setEveningTime(DateComponents(hour: 22, minute: 5)))
        let evening = h.center.items.filter { $0.id.hasPrefix("evening-") }
        #expect(evening.count == 1)
        #expect(evening.first?.repeats == true)
        #expect(evening.first?.at == DateComponents(hour: 22, minute: 5))
        // The morning requests are separate and stay untouched.
        #expect(h.center.items.contains { $0.id == "morning-2026-12-04" })
        #expect(h.recorder.profiles.count == 2)
    }

    @Test(arguments: [
        DateComponents(hour: 24, minute: 0), DateComponents(hour: -1, minute: 0),
        DateComponents(hour: 8, minute: 60), DateComponents(hour: 8, minute: -1),
        DateComponents(hour: 8), DateComponents(minute: 30),
    ])
    func invalidTime_isRejected_andNothingChanges(time: DateComponents) async {
        let h = await Self.harness()
        #expect(!(await h.vm.setMorningTime(time)))
        #expect(!(await h.vm.setEveningTime(time)))
        #expect(h.vm.morningTime == DateComponents(hour: 8, minute: 0))
        #expect(h.vm.eveningTime == DateComponents(hour: 21, minute: 0))
        #expect(h.recorder.profiles.isEmpty)
        #expect(h.recorder.morningTimes.isEmpty)
        #expect(h.center.items.isEmpty)
    }

    @Test func boundaryTimes_areAccepted() async {
        let h = await Self.harness()
        #expect(await h.vm.setMorningTime(DateComponents(hour: 0, minute: 0)))
        #expect(await h.vm.setEveningTime(DateComponents(hour: 23, minute: 59)))
    }

    @Test func unchangedTime_isANoOp() async {
        let h = await Self.harness()
        #expect(await h.vm.setMorningTime(DateComponents(hour: 8, minute: 0)))
        #expect(h.recorder.profiles.isEmpty)
    }

    @Test func timePickerDates_roundTrip() async {
        let h = await Self.harness()
        let date = h.vm.eveningDate
        #expect(Self.calendar.dateComponents([.hour, .minute], from: date) == DateComponents(hour: 21, minute: 0))
        #expect(await h.vm.setEveningTime(from: Self.calendar.date(bySettingHour: 19, minute: 45, second: 0, of: Self.now)!))
        #expect(h.vm.eveningTime == DateComponents(hour: 19, minute: 45))
    }

    // MARK: - Notification permission

    @Test func deniedPermission_isShown_withALinkToIOSSettings() async {
        let h = await Self.harness(center: FakeNotificationCenter(authorized: false))
        #expect(h.vm.notificationsDenied)
        #expect(h.vm.iosSettingsURL.absoluteString == "app-settings:")
    }

    @Test func grantedOrUndecidedPermission_showsNoWarning() async {
        let granted = await Self.harness(center: FakeNotificationCenter(authorized: true))
        #expect(!granted.vm.notificationsDenied)
        let undecided = await Self.harness(center: FakeNotificationCenter(authorized: false, permission: .notDetermined))
        #expect(!undecided.vm.notificationsDenied)
    }

    @Test func refreshingPermission_picksUpAChangeMadeInIOSSettings() async {
        let center = FakeNotificationCenter(authorized: false)
        let h = await Self.harness(center: center)
        #expect(h.vm.notificationsDenied)
        center.setPermission(.authorized)
        await h.vm.refreshNotificationPermission()
        #expect(!h.vm.notificationsDenied)
    }

    @Test func permissionBecomingAllowed_reschedulesEveningReminderOnce() async {
        let center = FakeNotificationCenter(authorized: false)
        let h = await Self.harness(center: center)
        #expect(h.vm.notificationsDenied)
        #expect(center.items.isEmpty)
        center.setAuthorized(true)
        await h.vm.refreshNotificationPermission()
        await h.vm.refreshNotificationPermission()
        #expect(!h.vm.notificationsDenied)
        #expect(center.items.filter { $0.id.hasPrefix("evening-") }.count == 1)
    }

    // MARK: - New quit date

    @Test func setNewQuitDate_banksSavings_andStartsPreparing() async throws {
        let h = await Self.harness()
        let before = HomeViewModelTests.quitProfile()
        let banked = ProgressCalculator.snapshot(profile: before, slips: [], now: Self.now, calendar: Self.calendar).moneySaved
        #expect(banked > 0)
        let date = Self.now.addingTimeInterval(5 * Self.day)
        #expect(await h.vm.setNewQuitDate(date))
        let saved = try #require(try await h.store.load())
        #expect(saved.phase == .preparing(quitDate: Self.calendar.startOfDay(for: date)))
        #expect(saved.bankedSavings == banked)
        #expect(saved.streakStart == nil)
        #expect(saved.relapseMode == before.relapseMode)
        #expect(h.recorder.profiles == [saved])
    }

    @Test func setNewQuitDate_neverResetsMoney_acrossTwoChanges() async throws {
        let h = await Self.harness()
        #expect(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(3 * Self.day)))
        let first = try #require(try await h.store.load()).bankedSavings
        #expect(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(4 * Self.day)))
        #expect(try await h.store.load()?.bankedSavings == first)
    }

    @Test func setNewQuitDate_today_startsTheStreakNow() async throws {
        let h = await Self.harness()
        #expect(await h.vm.setNewQuitDate(Self.now))
        let saved = try #require(try await h.store.load())
        #expect(saved.phase == .quit)
        #expect(saved.streakStart == Self.now)
        #expect(saved.bankedSavings > 0)
    }

    @Test(arguments: [-1, 61])
    func setNewQuitDate_outsideTheRule_isRejected(offset: Int) async throws {
        let h = await Self.harness()
        #expect(!(await h.vm.setNewQuitDate(Self.now.addingTimeInterval(Double(offset) * Self.day))))
        #expect(try await h.store.load() == HomeViewModelTests.quitProfile())
        #expect(h.recorder.profiles.isEmpty)
    }

    @Test func quitDateRange_isTheSharedRule() async {
        let h = await Self.harness()
        #expect(h.vm.quitDateRange == QuitDateRules.range(now: Self.now, calendar: Self.calendar))
    }

    // MARK: - Model

    @Test func deleteModel_failure_isReported_andStateStays() async {
        let h = await Self.harness()
        h.downloader.deleteFails = true
        h.vm.deleteModel()
        #expect(h.vm.deleteFailed)
        #expect(h.vm.modelState == .ready(URL(filePath: "/tmp/model")))
    }

    @Test func downloadAgain_startsTheSameService() async {
        let h = await Self.harness(modelState: .notDownloaded)
        h.vm.downloadModel()
        #expect(h.downloader.startCalls == 1)
    }

    @Test func afterDeletingTheModel_theCoachKeepsWorking_withTemplates() async throws {
        // Real service and gate on a temporary folder: ready -> delete -> not downloaded, then a reply.
        let root = URL.temporaryDirectory.appending(path: "settings-delete-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: ModelDownloadService.defaultRepo.split(separator: "/").last.map(String.init)!)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let marker = folder.appending(path: ModelDownloadService.completionMarker)
        try Data().write(to: marker)
        let service = ModelDownloadService(fetcher: NeverFetcher(), rootDirectory: root)
        let model = ScriptedCoachModel(tokens: ["Good evening."])
        let gated = ReadyGatedCoachModel(base: model, isReady: { FileManager.default.fileExists(atPath: marker.path) })
        let coach = CoachService(
            model: gated, catalog: Self.catalog, filter: SafetyFilterTests.sharedFilter,
            crisis: CrisisDetectorTests.sharedDetector, language: .en, regionCode: "DE")
        let task = CoachTask.evening(userText: "Fine.", snapshot: PromptBuilderTests.snapshot(), slippedToday: false)

        var reply: CoachReply?
        for await event in coach.run(task) { if case .finished(let r) = event { reply = r } }
        #expect(reply?.source == .ai)

        let store = InMemoryStore(profile: HomeViewModelTests.quitProfile())
        let reminders = ReminderSettings(defaults: UserDefaults(suiteName: "settings-tests-\(UUID().uuidString)")!)
        let center = FakeNotificationCenter()
        let vm = SettingsViewModel(
            profiles: store, journal: store, reminders: reminders,
            eveningReminder: EveningReminder(notifications: center, reminders: reminders), notifications: center,
            modelDownload: service, modelState: service.state,
            now: { Self.now }, calendar: Self.calendar,
            onMorningTimeChange: { _ in }, onRoute: { _ in }, onProfileChange: { _ in })
        #expect(vm.modelState == .ready(folder))
        vm.deleteModel()
        #expect(vm.modelState == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: folder.path))

        reply = nil
        for await event in coach.run(task) { if case .finished(let r) = event { reply = r } }
        #expect(reply?.source == .fallback)
        #expect(CheckInViewModelTests.templates(.eveningGood).contains(reply?.text ?? ""))
        #expect(model.streamCalls == 1)  // only the first reply reached the model
    }

    // MARK: - Routes

    /// Settings is a short list; triggers, the quit date, Pro, privacy and feedback are pages of their own.
    @Test func settingsPages_routeThroughTheClosure() async {
        let h = await Self.harness()
        let pages: [MainRoute] = [.settingsTriggers, .settingsQuitDate, .settingsPro, .settingsPrivacy, .settingsFeedback]
        pages.forEach { h.vm.open($0) }
        #expect(h.recorder.routes == pages)
    }

    @Test func proRow_onlyWhereProIsOfferedOrOwned() async {
        func free() -> FakeSubscriptionService { FakeSubscriptionService(status: .inactive) }
        #expect(await Self.harness(subscriptions: free(), offersPro: true).vm.showsProRow)
        #expect(await !Self.harness(modelState: .notDownloaded, subscriptions: free(), offersPro: false).vm.showsProRow)
        // Pro bought earlier, or a model still on the phone: the row stays to manage them.
        #expect(await Self.harness(modelState: .notDownloaded, offersPro: false).vm.showsProRow)
        #expect(await Self.harness(subscriptions: free(), offersPro: false).vm.showsProRow)
    }

    @Test func openAbout_routesThroughTheClosure() async {
        let h = await Self.harness()
        h.vm.openAbout()
        #expect(h.recorder.routes == [.about])
    }
}

private struct NeverFetcher: ModelFetcher {
    func listFiles(repo: String, wifiOnly: Bool) async throws -> [RemoteFile] { [] }
    func fetch(
        repo: String, file: RemoteFile, to destination: URL, wifiOnly: Bool, progress: @escaping @Sendable (Int64) -> Void
    ) async throws {}
}
