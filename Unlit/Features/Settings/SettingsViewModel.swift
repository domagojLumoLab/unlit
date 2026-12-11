import Combine
import Foundation
import Observation
import os
import UIKit

/// State and actions of the Settings screen. Views only read this and call it; navigation goes out
/// through `onRoute`. Every change that affects the morning messages (relapse mode, either reminder
/// time, a new quit date) is saved first and then announced through `onProfileChange`.
///
/// A change always starts from the profile in the store, not from a copy kept here, so a slip logged
/// on the home screen in the meantime is never overwritten.
@MainActor
@Observable
final class SettingsViewModel {
    private(set) var relapseMode: RelapseMode = .restart
    /// When the person usually wants a cigarette (also picked in onboarding); morning tips use them.
    private(set) var triggers: [Trigger] = []
    private(set) var morningTime: DateComponents
    private(set) var eveningTime: DateComponents
    /// Milestone notifications (Reminders section).
    private(set) var milestonesOn: Bool
    private(set) var modelState: ModelState
    /// DEBUG only: downloaded / total, speed and time left, shown under the progress.
    private(set) var downloadDebugText: String?
    /// True when the person has turned notifications off for the app; Settings then links to iOS Settings.
    private(set) var notificationsDenied = false
    /// Set when saving failed; the screen shows a short notice.
    private(set) var saveFailed = false
    /// "Restore purchases" found no active subscription for this Apple ID.
    private(set) var restoreFoundNothing = false
    private(set) var deleteFailed = false

    /// Opens the app's page in the iOS Settings app (`UIApplication.openSettingsURLString`).
    var iosSettingsURL: URL { URL(string: UIApplication.openSettingsURLString) ?? URL(filePath: "/") }

    /// One line on the state of the model, for the model row.
    var modelStatusText: String {
        switch appleIntelligence {
        case .ready: return String(localized: "Uses Apple Intelligence on this device.")
        case .preparing: return String(localized: "Apple Intelligence is still getting ready. Open Unlit again once it's done.")
        case .turnedOff, .unsupported: return gemmaStatusText
        }
    }

    /// Read once at launch: with Apple's model running the coach (or getting ready) no Gemma download is offered.
    let appleIntelligence: AppleIntelligenceStatus
    var offersDownload: Bool { appleIntelligence.offersGemmaDownload }

    private var gemmaStatusText: String {
        switch modelState {
        case .ready:
            String(localized: "Ready on this device (about 3.5 GB).")
        case .notDownloaded:
            String(localized: "Not on this device. The app works with short tips; the model can be downloaded again.")
        case .waitingForWiFi:
            String(localized: "Waiting for Wi-Fi to download the model.")
        case .downloading(let fraction):
            String(localized: "Downloading the model: \(Int((fraction * 100).rounded())) %")
        case .failed(let reason):
            reason.message
        }
    }

    /// Gemma's files can be deleted once they are complete. With Apple's coach a download stopped
    /// part-way can be deleted too: nothing else would ever finish or remove those files.
    var canDeleteModel: Bool {
        switch modelState {
        case .ready: true
        case .notDownloaded: false
        case .downloading, .waitingForWiFi, .failed: !offersDownload
        }
    }
    /// "Download again" is offered for every state in which nothing is running or ready.
    /// The model is the AI coach, so it is only downloaded with Pro.
    var canDownloadModel: Bool {
        guard offersDownload, isSubscribed else { return false }
        return switch modelState {
        case .notDownloaded, .waitingForWiFi, .failed: true
        case .downloading, .ready: false
        }
    }

    var quitDateRange: ClosedRange<Date> { QuitDateRules.range(now: now(), calendar: calendar) }
    /// The reminder times as dates (today at that time), for the time pickers.
    var morningDate: Date { date(for: morningTime) }
    var eveningDate: Date { date(for: eveningTime) }

    @ObservationIgnored private let profiles: any ProfileStore
    @ObservationIgnored private let journal: any JournalStore
    @ObservationIgnored private let reminders: ReminderSettings
    @ObservationIgnored private let eveningReminder: EveningReminder
    @ObservationIgnored private let milestoneNotifier: MilestoneNotifier
    @ObservationIgnored private let notifications: any NotificationCenterClient
    @ObservationIgnored private let modelDownload: any ModelDownloading
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let onMorningTimeChange: (DateComponents) -> Void
    @ObservationIgnored private let onRoute: (MainRoute) -> Void
    @ObservationIgnored private let onProfileChange: (QuitProfile) -> Void
    @ObservationIgnored private let unloadModel: @MainActor () async -> Void
    /// Today's morning message, for the DEBUG test notification.
    @ObservationIgnored private let testMessage: @MainActor () async -> String
    /// The memory release started by `deleteModel()`, kept so tests can await it.
    @ObservationIgnored private(set) var unloadTask: Task<Void, Never>?
    @ObservationIgnored private let subscriptions: any Subscribing
    @ObservationIgnored private var stateSubscription: AnyCancellable?
    @ObservationIgnored private var proSubscription: AnyCancellable?
    @ObservationIgnored private var bytesSubscription: AnyCancellable?
    @ObservationIgnored private var speedometer = DownloadSpeedometer()
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "settings")

    /// `modelState` must publish on the main queue. `onMorningTimeChange` hands the new morning time to
    /// the scheduler before the profile change makes it regenerate.
    init(
        profiles: any ProfileStore,
        journal: any JournalStore,
        reminders: ReminderSettings,
        eveningReminder: EveningReminder,
        notifications: any NotificationCenterClient,
        modelDownload: any ModelDownloading,
        modelState: AnyPublisher<ModelState, Never>,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current,
        onMorningTimeChange: @escaping (DateComponents) -> Void,
        onRoute: @escaping (MainRoute) -> Void,
        onProfileChange: @escaping (QuitProfile) -> Void,
        unloadModel: @escaping @MainActor () async -> Void = {},
        subscriptions: any Subscribing = UnlockedSubscriptions(),
        offersPro: Bool = true,
        appleIntelligence: AppleIntelligenceStatus = .unsupported,
        milestoneNotifier: MilestoneNotifier? = nil,
        testMessage: @escaping @MainActor () async -> String = { "" }
    ) {
        self.testMessage = testMessage
        self.offersPro = offersPro
        self.milestoneNotifier = milestoneNotifier ?? MilestoneNotifier(notifications: notifications, reminders: reminders)
        milestonesOn = reminders.milestonesOn
        self.appleIntelligence = appleIntelligence
        self.unloadModel = unloadModel
        self.subscriptions = subscriptions
        self.profiles = profiles
        self.journal = journal
        self.reminders = reminders
        self.eveningReminder = eveningReminder
        self.notifications = notifications
        self.modelDownload = modelDownload
        self.now = now
        self.calendar = calendar
        self.onMorningTimeChange = onMorningTimeChange
        self.onRoute = onRoute
        self.onProfileChange = onProfileChange
        morningTime = reminders.morningTime
        eveningTime = reminders.eveningTime
        self.modelState = .notDownloaded
        // Combine ↔ async: the subscription status is a long-lived stream; a purchase in the Pro sheet
        // (or an expiry) updates this screen without a reload. The services publish on the main actor.
        proSubscription = subscriptions.status.sink { [weak self] status in
            MainActor.assumeIsolated { self?.isSubscribed = status == .active }
        }
        // Combine ↔ async: the download state is a long-lived stream (it replays the current value
        // on subscribe and keeps publishing while a download runs), so a subscription keeps
        // `modelState` current for as long as the screen lives.
        stateSubscription = modelState.sink { [weak self] state in
            MainActor.assumeIsolated { self?.modelState = state }
        }
        #if DEBUG
        // Combine ↔ async: byte counts arrive several times a second while the async download runs;
        // each one feeds the speedometer for the DEBUG readout.
        bytesSubscription = modelDownload.bytes.sink { [weak self] bytes in
            MainActor.assumeIsolated {
                guard let self, let bytes else { return }
                self.speedometer.record(bytes, at: Date())
                self.downloadDebugText = self.speedometer.debugText
            }
        }
        #endif
    }

    // MARK: Loading

    func load() async {
        do {
            if let profile = try await profiles.load() {
                relapseMode = profile.relapseMode
                triggers = profile.triggers
            }
        } catch {
            Self.log.error("Loading the profile failed: \(String(describing: error))")
        }
        morningTime = reminders.morningTime
        eveningTime = reminders.eveningTime
        await refreshNotificationPermission()
    }

    /// Re-reads the permission; called on appearing and when the app returns from iOS Settings.
    func refreshNotificationPermission() async {
        let wasDenied = notificationsDenied
        notificationsDenied = await notifications.permission() == .denied
        // Allowed in iOS Settings: the evening request was skipped while denied, so add it back now.
        if wasDenied, !notificationsDenied {
            await eveningReminder.schedule()
            await milestoneNotifier.schedule(profile: await currentProfile(), now: now())
        }
    }

    // MARK: Routes

    func openAbout() { onRoute(.about) }
    /// One of the Settings pages (triggers, quit date, Pro, privacy, feedback).
    func open(_ route: MainRoute) { onRoute(route) }
    func openMilestones() { onRoute(.milestones) }

    /// Milestone notifications on or off; the celebration in the app stays either way.
    func setMilestonesOn(_ on: Bool) async {
        reminders.setMilestonesOn(on)
        milestonesOn = on
        await milestoneNotifier.schedule(profile: await currentProfile(), now: now())
    }

    #if DEBUG
    func openModelLab() { onRoute(.modelLab) }

    nonisolated static let testNotificationID = "debug-test-notification"

    /// DEBUG: schedules today's morning message 10 seconds from now, long enough to leave the app
    /// (a notification only shows while Unlit is in the background). Asks for permission when it was
    /// never asked; returns false when notifications are not allowed.
    func sendTestNotification() async -> Bool {
        if await notifications.permission() == .notDetermined {
            guard await notifications.requestAuthorization() else { return false }
        }
        guard await notifications.permission() == .authorized else { return false }
        let fireDate = now().addingTimeInterval(10)
        let at = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        do {
            try await notifications.add(
                id: Self.testNotificationID, title: MorningMessageScheduler.notificationTitle,
                body: await testMessage(), at: at)
            return true
        } catch {
            Self.log.error("Test notification failed: \(String(describing: error))")
            return false
        }
    }
    #endif

    // MARK: Relapse mode

    @discardableResult
    func setRelapseMode(_ mode: RelapseMode) async -> Bool {
        guard var profile = await currentProfile() else { return false }
        profile.relapseMode = mode
        guard await save(profile) else { return false }
        relapseMode = mode
        onProfileChange(profile)
        return true
    }

    // MARK: Subscription

    private(set) var isSubscribed = false
    /// The phone can run the AI coach (`AppEnvironment.deviceFitsModel`); Pro is only offered then.
    let offersPro: Bool
    var showsProOffer: Bool { offersPro && !isSubscribed }
    /// The Unlit Pro row: hidden on phones that cannot run the coach, unless Pro or a model is there.
    var showsProRow: Bool { offersPro || isSubscribed || canDeleteModel }

    /// The Pro sheet; `onDone` closes it after a purchase or "Not now".
    func makePaywall(onDone: @escaping @MainActor () -> Void) -> PaywallViewModel {
        PaywallViewModel(subscriptions: subscriptions, onUnlocked: onDone, onNotNow: onDone)
    }

    func restorePurchases() async {
        await subscriptions.restore()
        restoreFoundNothing = subscriptions.currentStatus != .active
    }

    // MARK: Triggers

    /// The triggers offered (`other` says nothing a tip could use).
    static let offeredTriggers = OnboardingViewModel.offeredTriggers

    /// Adds or removes one trigger. The profile change makes the morning messages regenerate.
    @discardableResult
    func toggleTrigger(_ trigger: Trigger) async -> Bool {
        guard var profile = await currentProfile() else { return false }
        var picked = Set(profile.triggers)
        if picked.contains(trigger) { picked.remove(trigger) } else { picked.insert(trigger) }
        profile.triggers = Trigger.allCases.filter(picked.contains)
        guard await save(profile) else { return false }
        triggers = profile.triggers
        onProfileChange(profile)
        return true
    }

    // MARK: Reminder times

    /// Returns `false` and changes nothing for an invalid time (hour 0 to 23, minute 0 to 59).
    @discardableResult
    func setMorningTime(_ time: DateComponents) async -> Bool {
        guard ReminderSettings.isValid(time) else { return false }
        guard time != morningTime else { return true }
        reminders.setMorningTime(time)
        morningTime = time
        onMorningTimeChange(time)
        await announceCurrentProfile()
        return true
    }

    @discardableResult
    func setEveningTime(_ time: DateComponents) async -> Bool {
        guard ReminderSettings.isValid(time) else { return false }
        guard time != eveningTime else { return true }
        reminders.setEveningTime(time)
        eveningTime = time
        await eveningReminder.schedule()
        await announceCurrentProfile()
        return true
    }

    @discardableResult
    func setMorningTime(from date: Date) async -> Bool { await setMorningTime(components(of: date)) }

    @discardableResult
    func setEveningTime(from date: Date) async -> Bool { await setEveningTime(components(of: date)) }

    private func components(of date: Date) -> DateComponents {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return DateComponents(hour: parts.hour, minute: parts.minute)
    }

    private func date(for time: DateComponents) -> Date {
        calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: now()
        ) ?? now()
    }

    /// Times live in the settings, not in the profile; the profile is announced so the morning messages
    /// regenerate for the new times.
    private func announceCurrentProfile() async {
        if let profile = await currentProfile() { onProfileChange(profile) }
    }

    // MARK: Quit date

    /// Banks the savings and starts preparing for `date` (today to 60 days ahead; today starts the
    /// streak now). Money is never reset. Returns `false` and changes nothing for an invalid date or a
    /// failed save.
    @discardableResult
    func setNewQuitDate(_ date: Date) async -> Bool {
        guard let profile = await currentProfile() else { return false }
        let slips = (try? await journal.slips()) ?? []
        guard let updated = QuitDateRules.profile(
            settingQuitDate: date, profile: profile, slips: slips, now: now(), calendar: calendar
        ) else { return false }
        guard await save(updated) else { return false }
        onProfileChange(updated)
        return true
    }

    // MARK: Model

    /// Removes the model from the device. The state becomes `.notDownloaded` and the app keeps
    /// working with templates; the person can download it again.
    func deleteModel() {
        do {
            try modelDownload.deleteModel()
            deleteFailed = false
            // The files are gone; also free the ~2.8 GB the loaded model holds (M-1). Not when the coach runs
            // on Apple's model: these were old Gemma files and the coach stays loaded.
            if appleIntelligence != .ready {
                unloadTask = Task { [unloadModel] in await unloadModel() }
            }
        } catch {
            Self.log.error("Deleting the model failed: \(String(describing: error))")
            deleteFailed = true
        }
    }

    /// The same Wi-Fi-only service as in onboarding.
    func downloadModel() {
        guard offersDownload else { return }
        modelDownload.start()
    }

    // MARK: Store

    private func currentProfile() async -> QuitProfile? {
        do {
            return try await profiles.load()
        } catch {
            Self.log.error("Loading the profile failed: \(String(describing: error))")
            saveFailed = true
            return nil
        }
    }

    private func save(_ profile: QuitProfile) async -> Bool {
        do {
            try await profiles.save(profile)
            saveFailed = false
            return true
        } catch {
            Self.log.error("Saving the profile failed: \(String(describing: error))")
            saveFailed = true
            return false
        }
    }
}
