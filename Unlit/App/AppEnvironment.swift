import Darwin
import Combine
import Foundation

/// The app's services, wired once at launch. Later view models get what they need from here.
@MainActor
struct AppEnvironment {
    let profiles: any ProfileStore
    let journal: any JournalStore
    let messages: any MessageStore
    let notifications: any NotificationCenterClient
    let catalog: ContentCatalog
    let language: AppLanguage
    let coachService: CoachService
    let modelDownload: any ModelDownloading
    /// Unlit Pro is the AI coach; without it the coach uses short tips and templates (`AppCoordinator`).
    let subscriptions: any Subscribing
    /// The device has room for the AI model (`MemoryGatedCoachModel`). Pro is only offered then:
    /// elsewhere it would add nothing.
    let deviceFitsModel: Bool
    /// Read once at launch: `.ready` means the coach runs on Apple's model and Gemma is never downloaded.
    let appleIntelligence: AppleIntelligenceStatus
    let scheduler: MorningMessageScheduler
    /// Morning and evening reminder times (Settings), and the static evening notification.
    let reminders: ReminderSettings
    let eveningReminder: EveningReminder
    let milestoneNotifier: MilestoneNotifier
    let milestoneMemory: MilestoneMemory
    /// The pause after launch before any model work (load, warm-up, AI morning messages). Loading the
    /// weights and running them on the GPU while the first screen appears made the app stutter for a few
    /// seconds. Previews and tests pass none.
    let launchSettle: @Sendable () async -> Void
    /// Long enough for the first screen and the first taps; SOS still loads the model at once if opened sooner.
    static let liveLaunchSettle: Duration = .seconds(4)

    /// The download service resumes a wanted download by itself once Wi-Fi is there. With Apple's model
    /// (ready or still preparing) no Gemma download is offered, so it never hears about Wi-Fi.
    static func gemmaWiFi(appleIntelligence: AppleIntelligenceStatus, live: AnyPublisher<Bool, Never>) -> AnyPublisher<Bool, Never> {
        appleIntelligence.offersGemmaDownload ? live : Empty().eraseToAnyPublisher()
    }

    /// Whether the coach's model can answer (SOS and check-in show the "short tips only" note without it).
    /// Apple's model is there from launch; Gemma once its download is complete. `.preparing` stays false
    /// for this run even with old Gemma files on disk: the coach was built for Apple's model at launch.
    /// Without Unlit Pro it is false as well.
    var coachAvailable: AnyPublisher<Bool, Never> {
        let model: AnyPublisher<Bool, Never> = switch appleIntelligence {
        case .ready: Just(true).eraseToAnyPublisher()
        case .preparing: Just(false).eraseToAnyPublisher()
        case .turnedOff, .unsupported:
            modelDownload.state.map { if case .ready = $0 { true } else { false } }.eraseToAnyPublisher()
        }
        return model.combineLatest(hasPro) { $0 && $1 }.removeDuplicates().eraseToAnyPublisher()
    }

    /// The phone could run the AI coach but Unlit Pro is not active (SOS and check-in say where to get it).
    var proMissing: AnyPublisher<Bool, Never> {
        guard deviceFitsModel else { return Just(false).eraseToAnyPublisher() }
        return hasPro.map { !$0 }.eraseToAnyPublisher()
    }

    /// Unlit Pro is active. `unknown` (before the first check) counts as Pro, as in `AppCoordinator`.
    var hasPro: AnyPublisher<Bool, Never> {
        subscriptions.status.map { $0 != .inactive }.removeDuplicates().eraseToAnyPublisher()
    }

    /// Profile changes (onboarding, settings, slips) that the scheduler reacts to.
    private let profileChangeSubject = PassthroughSubject<QuitProfile, Never>()
    var profileChanges: AnyPublisher<QuitProfile, Never> { profileChangeSubject.eraseToAnyPublisher() }

    init(
        profiles: any ProfileStore,
        journal: any JournalStore,
        messages: any MessageStore,
        notifications: any NotificationCenterClient,
        catalog: ContentCatalog,
        language: AppLanguage,
        coachService: CoachService,
        modelDownload: any ModelDownloading,
        subscriptions: any Subscribing = UnlockedSubscriptions(),
        deviceFitsModel: Bool = true,
        appleIntelligence: AppleIntelligenceStatus = .unsupported,
        defaults: UserDefaults = .standard,
        debounceInterval: DispatchQueue.SchedulerTimeType.Stride = .seconds(1),
        launchSettle: @escaping @Sendable () async -> Void = {}
    ) {
        self.launchSettle = launchSettle
        self.profiles = profiles
        self.journal = journal
        self.messages = messages
        self.notifications = notifications
        self.catalog = catalog
        self.language = language
        self.coachService = coachService
        self.modelDownload = modelDownload
        self.subscriptions = subscriptions
        self.deviceFitsModel = deviceFitsModel
        self.appleIntelligence = appleIntelligence
        reminders = ReminderSettings(defaults: defaults)
        eveningReminder = EveningReminder(notifications: notifications, reminders: reminders)
        milestoneNotifier = MilestoneNotifier(notifications: notifications, reminders: reminders)
        milestoneMemory = MilestoneMemory(defaults: defaults)
        scheduler = MorningMessageScheduler(
            coach: coachService, profiles: profiles, journal: journal, messages: messages,
            notifications: notifications, catalog: catalog, language: language,
            morningTime: reminders.morningTime, defaults: defaults,
            debounceInterval: debounceInterval
        )
    }

    func publishProfileChange(_ profile: QuitProfile) { profileChangeSubject.send(profile) }

    /// The closure view models (Tasks 11 and 13) receive instead of the environment.
    var onProfileChange: (QuitProfile) -> Void {
        { [profileChangeSubject] in profileChangeSubject.send($0) }
    }

    // MARK: - Live

    /// StoreKit, except in a DEBUG build launched with `-UnlitUnlocked` (screenshots past the paywall
    /// when the app is not run from Xcode with `Unlit.storekit`).
    private static func liveSubscriptions() -> any Subscribing {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-UnlitUnlocked") { return UnlockedSubscriptions() }
        #endif
        return StoreKitSubscriptionService()
    }

    static func live() -> AppEnvironment {
        // Opens the database on first use and retries; never falls back to memory (see `LazyStore`).
        let store = LazyStore()
        let language = AppLanguage.resolve(preferred: Locale.preferredLanguages)
        let catalog = ContentCatalog()
        let repo = ModelDownloadService.defaultRepo
        let root = URL.applicationSupportDirectory.appending(path: "Models")
        // Same folder `ModelDownloadService` writes to.
        let modelDirectory = root.appending(path: repo.split(separator: "/").last.map(String.init) ?? repo)
        // Picked once: with Apple Intelligence ready the coach runs on Apple's on-device model, otherwise on
        // Gemma as before. The app does not switch while it runs.
        let appleIntelligence = AppleIntelligenceStatus.current
        let model: any CoachModel
        if appleIntelligence == .ready {
            model = AppleCoachModel()
        } else {
            let mlx = MLXCoachModel(modelID: repo, modelDirectory: root, localModelDirectory: modelDirectory)
            // Nothing reaches MLX until the download's completion marker exists.
            let marker = modelDirectory.appending(path: ModelDownloadService.completionMarker).path
            // 4 GB iPhones cannot hold the model: there the app stays on templates instead of being killed.
            let fits = MemoryGatedCoachModel(base: mlx, availableBytes: { Int(os_proc_available_memory()) })
            model = ReadyGatedCoachModel(base: fits, isReady: { FileManager.default.fileExists(atPath: marker) })
        }
        let coach = CoachService(
            model: model, catalog: catalog, filter: SafetyFilter(), crisis: CrisisDetector(), medical: MedicalDetector(),
            language: language, regionCode: Locale.current.region?.identifier
        )
        return AppEnvironment(
            profiles: store, journal: store, messages: store,
            notifications: SystemNotificationCenterClient(), catalog: catalog, language: language,
            coachService: coach,
            modelDownload: ModelDownloadService(
                fetcher: HubModelFetcher(), repo: repo, rootDirectory: root, wifiAvailable: gemmaWiFi(appleIntelligence: appleIntelligence, live: WiFiAvailability.live())),
            subscriptions: liveSubscriptions(),
            // Read at launch, before the model is loaded, so it is the app's whole headroom.
            deviceFitsModel: appleIntelligence == .ready
                || MemoryGatedCoachModel.fits(availableBytes: Int(os_proc_available_memory())),
            appleIntelligence: appleIntelligence,
            launchSettle: { try? await Task.sleep(for: liveLaunchSettle) }
        )
    }

    #if DEBUG
    /// In-memory store, no model, no system notifications: for SwiftUI previews.
    static func preview() -> AppEnvironment {
        // swiftlint:disable:next force_try
        let store = try! SwiftDataStore(inMemory: true)
        let catalog = ContentCatalog()
        let coach = CoachService(
            model: nil, catalog: catalog, filter: SafetyFilter(), crisis: CrisisDetector(),
            language: .en, regionCode: "DE"
        )
        return AppEnvironment(
            profiles: store, journal: store, messages: store, notifications: PreviewNotificationCenter(),
            catalog: catalog, language: .en, coachService: coach,
            modelDownload: ModelDownloadService(
                fetcher: HubModelFetcher(), rootDirectory: URL.temporaryDirectory.appending(path: "PreviewModels")
            ),
            defaults: UserDefaults(suiteName: "preview-\(UUID().uuidString)") ?? .standard
        )
    }
    #endif
}

#if DEBUG
private struct PreviewNotificationCenter: NotificationCenterClient {
    func requestAuthorization() async -> Bool { false }
    func permission() async -> NotificationPermission { .notDetermined }
    func pendingIDs() async -> [String] { [] }
    func add(id: String, title: String, body: String, at: DateComponents) async throws {}
    func addDaily(id: String, title: String, body: String, at: DateComponents) async throws {}
    func removeAll(prefix: String) async {}
}
#endif
