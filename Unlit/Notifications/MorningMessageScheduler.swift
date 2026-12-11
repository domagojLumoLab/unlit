import BackgroundTasks
import Combine
import Foundation
import os
import Synchronization

/// Generates the next 7 morning messages ahead of time and schedules them as local notifications,
/// because a local notification cannot run the on-device model when it fires.
///
/// - Each day's message comes from the progress snapshot projected to that day (`now` = that day's
///   delivery time) and the recovery fact reached by then. AI text goes through `CoachService`
///   (safety layer included); without a model, or on any failure, the `morning` template is used.
/// - Before the quit date the message is a countdown ("still X days"), not an AI text.
/// - Each day also carries one curated tip (`ContentCatalog.dailyTip`): a tip for one of the person's
///   triggers (picked in onboarding, preparation log and slips) or a small general challenge.
/// - Messages are stored, so `todayMessage` works with notifications denied. Existing AI messages are
///   kept unless the profile (or the slip log) changed since they were generated.
/// - Generation is one item at a time, so an SOS or craving request is only ever queued behind the
///   current item, never behind the whole batch. Each generated message is stored as soon as it is
///   ready, so a refresh cut short (the app went to the background, `cancelRefresh()`) keeps what it made.
/// - The 7 notifications are scheduled first, from stored messages or templates, and each is replaced
///   as its AI message is made, so a refresh cut short (or the app killed meanwhile) still delivers.
@MainActor
final class MorningMessageScheduler {
    nonisolated static let backgroundTaskIdentifier = "com.lumolab.unlit.refresh"
    nonisolated static let defaultMorningTime = DateComponents(hour: 8, minute: 0)
    /// Default for the evening reminder (`EveningReminder`, changed in Settings).
    nonisolated static let defaultEveningTime = DateComponents(hour: 21, minute: 0)

    /// The brand name; it is not translated.
    nonisolated static let notificationTitle = "Unlit"
    nonisolated static let idPrefix = "morning-"
    private static let days = 7
    private static let fingerprintKey = "MorningMessageScheduler.fingerprint"
    /// Raise when the rules for what a message says change, so messages saved under the old rules are
    /// made again. 2: a recovery fact only on the first morning after it is reached. 3: the reason
    /// always follows a colon in the templates.
    static let rulesVersion = 3
    private nonisolated static let log = Logger(subsystem: "com.lumolab.unlit", category: "morning")

    /// Read from `ReminderSettings` at launch and set by Settings; applies from the next `refresh`.
    var morningTime: DateComponents
    /// False while the app is locked (no active subscription): a refresh then removes every morning
    /// request, schedules none and never touches the model.
    var isEnabled: () async -> Bool = { true }

    private let coach: CoachService
    private let profiles: any ProfileStore
    private let journal: any JournalStore
    private let messages: any MessageStore
    private let notifications: any NotificationCenterClient
    private let catalog: ContentCatalog
    private let language: AppLanguage
    private let calendar: Calendar
    private let defaults: UserDefaults
    private nonisolated let clock: @Sendable () -> Date
    private let debounceScheduler: DispatchQueue
    private let debounceInterval: DispatchQueue.SchedulerTimeType.Stride
    private var cancellables = Set<AnyCancellable>()
    private let savedSubject = PassthroughSubject<Date, Never>()
    /// The day of each message saved, so a screen already showing that day's message can reload it.
    var messagesSaved: AnyPublisher<Date, Never> { savedSubject.eraseToAnyPublisher() }
    private var inFlight: Task<Void, Never>?
    /// Every refresh not yet finished (queued ones included), for `cancelRefresh()`.
    private var running: [UUID: Task<Void, Never>] = [:]

    init(
        coach: CoachService,
        profiles: any ProfileStore,
        journal: any JournalStore,
        messages: any MessageStore,
        notifications: any NotificationCenterClient,
        catalog: ContentCatalog,
        language: AppLanguage,
        calendar: Calendar = .current,
        morningTime: DateComponents = MorningMessageScheduler.defaultMorningTime,
        defaults: UserDefaults = .standard,
        clock: @escaping @Sendable () -> Date = { Date() },
        debounceScheduler: DispatchQueue = .main,
        debounceInterval: DispatchQueue.SchedulerTimeType.Stride = .seconds(1)
    ) {
        self.coach = coach
        self.profiles = profiles
        self.journal = journal
        self.messages = messages
        self.notifications = notifications
        self.catalog = catalog
        self.language = language
        self.calendar = calendar
        self.morningTime = morningTime
        self.defaults = defaults
        self.clock = clock
        self.debounceScheduler = debounceScheduler
        self.debounceInterval = debounceInterval
    }

    // MARK: - Refresh

    /// Generates (or reuses) the messages for the next 7 delivery times and schedules them.
    /// Overlapping calls run one after another.
    ///
    /// `allowAI: false` (background refresh) never touches the model: stored messages are kept and
    /// missing or stale days get the template, so the 7 notifications are re-scheduled quickly and the
    /// model is left for the next foreground refresh. Cancelling the caller cancels the refresh.
    func refresh(now: Date, allowAI: Bool = true) async {
        let previous = inFlight
        let id = UUID()
        let task = Task { @MainActor in
            await previous?.value
            if !Task.isCancelled { await self.performRefresh(now: now, allowAI: allowAI) }
            self.running[id] = nil
        }
        inFlight = task
        running[id] = task
        // Unstructured task above (so queued refreshes chain), hence cancellation is forwarded by hand.
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    /// Cancels every refresh in flight or queued (the app went to the background). Messages already
    /// generated stay stored; a model run in progress is cancelled by `CoachService.suspend()`.
    func cancelRefresh() {
        running.values.forEach { $0.cancel() }
    }

    private func performRefresh(now: Date, allowAI: Bool) async {
        guard await isEnabled() else {
            await notifications.removeAll(prefix: Self.idPrefix)
            return
        }
        guard let profile = try? await profiles.load() else {
            await notifications.removeAll(prefix: Self.idPrefix)
            return
        }
        let slips = (try? await journal.slips()) ?? []
        let triggers = Trigger.top(chosen: profile.triggers, smokeLog: (try? await journal.smokeLog()) ?? [], slips: slips)
        let today = calendar.startOfDay(for: now)
        let slots = deliveryDates(after: now)
        let slotDays = slots.map { calendar.startOfDay(for: $0) }

        let fingerprint = Self.fingerprint(profile: profile, slips: slips, triggers: triggers, language: language)
        var changed = defaults.string(forKey: Self.fingerprintKey) != fingerprint
        // Without AI, only a changed profile makes a stored message stale.
        let stored = (try? await messages.messages(from: today, to: slotDays.last ?? today)) ?? []
        var storedByDay = Dictionary(stored.map { ($0.date, $0) }, uniquingKeysWith: { _, last in last })

        // The Today screen needs today's message even once today's slot has passed.
        var targets = slots.map { ($0, calendar.startOfDay(for: $0)) }
        if !slotDays.contains(today) { targets.insert((now, today), at: 0) }

        if changed, allowAI {
            // Stale messages become templates first (no model, fast), and only then is the new
            // fingerprint stored. A refresh cut short below (background) then leaves no old profile's
            // AI text marked as current, and the next refresh keeps every AI message already made.
            var templates: [MorningMessage] = []
            for (moment, day) in targets {
                templates.append(await generate(for: moment, day: day, profile: profile, slips: slips, triggers: triggers, allowAI: false))
            }
            if Task.isCancelled { return }
            do {
                try await messages.replaceMessages(templates)
                defaults.set(fingerprint, forKey: Self.fingerprintKey)
                templates.forEach { savedSubject.send($0.date) }
                storedByDay = Dictionary(templates.map { ($0.date, $0) }, uniquingKeysWith: { _, last in last })
                changed = false
            } catch {
                Self.log.error("Saving morning templates failed: \(String(describing: error))")
            }
        }

        // Scheduled before any AI text is generated: a refresh cut short (background, or the app
        // killed while the model loads) still leaves 7 notifications. Days without a current stored
        // message get the template for now; each AI message replaces its notification once made.
        var initial: [Date: MorningMessage] = [:]
        for (moment, day) in targets {
            if !changed, let existing = storedByDay[day] {
                initial[day] = existing
            } else {
                initial[day] = await generate(for: moment, day: day, profile: profile, slips: slips, triggers: triggers, allowAI: false)
            }
        }
        if Task.isCancelled { return }
        let slotsByDay = Dictionary(zip(slotDays, slots), uniquingKeysWith: { first, _ in first })
        let authorized = await scheduleAll(slots: slots, byDay: initial)

        for (moment, day) in targets {
            if Task.isCancelled { return }
            if !changed, let existing = storedByDay[day], existing.isAIGenerated || !allowAI { continue }
            let message = await generate(for: moment, day: day, profile: profile, slips: slips, triggers: triggers, allowAI: allowAI)
            // Cut short mid-generation: the reply is a template made by the cancellation, not stored.
            if Task.isCancelled { return }
            if authorized, message.text != initial[day]?.text, let slot = slotsByDay[day] {
                await schedule(message, at: slot)
            }
            // Stored at once, so a refresh cut short by the background keeps every finished day.
            do {
                try await messages.replaceMessages([message])
                savedSubject.send(message.date)
            } catch {
                Self.log.error("Saving a morning message failed: \(String(describing: error))")
            }
        }
    }

    /// Replaces every morning notification with one per slot. Returns whether notifications are allowed.
    private func scheduleAll(slots: [Date], byDay: [Date: MorningMessage]) async -> Bool {
        await notifications.removeAll(prefix: Self.idPrefix)
        guard await isEnabled() else { return false }
        // Never prompts here: onboarding asks once; a refresh must not pop the system dialog later (M-9).
        guard await notifications.permission() == .authorized else { return false }
        for slot in slots {
            guard let message = byDay[calendar.startOfDay(for: slot)] else { continue }
            await schedule(message, at: slot)
        }
        return true
    }

    /// Adds (or replaces, same id) the notification for one slot.
    private func schedule(_ message: MorningMessage, at slot: Date) async {
        // Locked while this refresh was generating: nothing more is added.
        guard await isEnabled() else { return }
        let at = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: slot)
        do {
            try await notifications.add(id: Self.notificationID(for: slot, calendar: calendar), title: Self.notificationTitle, body: message.text, at: at)
        } catch {
            Self.log.error("Scheduling notification failed: \(String(describing: error))")
        }
    }

    /// The next 7 occurrences of `morningTime` strictly after `now`. A time the calendar cannot build
    /// (an hour or minute out of range) yields no slot for any day, so the search is bounded: it
    /// looks at most `days + 1` days ahead and then returns what it found.
    func deliveryDates(after now: Date) -> [Date] {
        var dates: [Date] = []
        var day = calendar.startOfDay(for: now)
        // Today's slot may already have passed, hence one more day than `days`.
        for _ in 0...Self.days {
            if let slot = calendar.date(
                bySettingHour: morningTime.hour ?? 8, minute: morningTime.minute ?? 0, second: 0, of: day
            ), slot > now {
                dates.append(slot)
            }
            if dates.count == Self.days { break }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return dates
    }

    private static func notificationID(for slot: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: slot)
        return String(format: "%@%04d-%02d-%02d", idPrefix, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func fingerprint(profile: QuitProfile, slips: [Slip], triggers: [Trigger], language: AppLanguage) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(profile)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        return "\(data)|slips:\(slips.count):\(slips.map(\.date).max()?.timeIntervalSince1970 ?? 0)|triggers:\(triggers.map(\.rawValue).joined(separator: ","))|\(language.rawValue)|rules:\(rulesVersion)"
    }

    // MARK: - Today

    /// Today's stored message, or one generated now. Never empty, with or without notification permission.
    ///
    /// - `allowAI: false` never touches the model (the Home screen uses it, so it cannot wait behind the
    ///   model gate): the stored message, else the template for the current state, which is not stored.
    /// - `useStored: false` skips the stored message, for after a slip or a new quit date, when a stored
    ///   message may predate the change.
    func todayMessage(now: Date, allowAI: Bool = true, useStored: Bool = true) async -> MorningMessage {
        let today = calendar.startOfDay(for: now)
        if useStored, let stored = try? await messages.messages(from: today, to: today).first { return stored }
        guard let profile = try? await profiles.load() else { return placeholderMessage(day: today) }
        let slips = (try? await journal.slips()) ?? []
        let triggers = Trigger.top(chosen: profile.triggers, smokeLog: (try? await journal.smokeLog()) ?? [], slips: slips)
        let message = await generate(for: now, day: today, profile: profile, slips: slips, triggers: triggers, allowAI: allowAI)
        if allowAI { try? await messages.replaceMessages([message]) }
        return message
    }

    /// Greeting for a person who has not set up a profile yet.
    private func placeholderMessage(day: Date) -> MorningMessage {
        let template = catalog.fallback(.morning, language: language, index: 0)
        let text = CoachService.render(template, values: [
            "day": "0",
            "money": CoachFormat.money(0, currencyCode: "EUR", language: language),
            "reason": nil,
            "fact": nil,
        ])
        return MorningMessage(date: day, text: text, isAIGenerated: false)
    }

    // MARK: - Generation

    private func generate(
        for moment: Date, day: Date, profile: QuitProfile, slips: [Slip], triggers: [Trigger], allowAI: Bool = true
    ) async -> MorningMessage {
        // Calendar days since a fixed point, so tips rotate by date and every day gets the same tip
        // however often it is regenerated.
        let dayNumber = calendar.ordinality(of: .day, in: .era, for: day) ?? 0
        // The profile as it will be on that day (a quit date may be reached in between).
        let projected = ProgressCalculator.reachQuitDateIfNeeded(profile: profile, now: moment)
        if case .preparing(let quitDate) = projected.phase {
            let left = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: moment), to: calendar.startOfDay(for: quitDate)
            ).day ?? 0
            let tip = catalog.dailyTip(dayNumber: dayNumber, triggers: triggers, beforeQuit: true, language: language)
            let text = catalog.countdownText(daysLeft: max(0, left), reason: profile.reasons.first, language: language, tip: tip)
            return MorningMessage(date: day, text: text, isAIGenerated: false)
        }
        let snapshot = ProgressCalculator.snapshot(profile: projected, slips: slips, now: moment, calendar: calendar)
        // Only a fact reached since the previous morning: the same one is not repeated for weeks. Without
        // one the sentence is dropped (template and prompt).
        let dayBefore = calendar.date(byAdding: .day, value: -1, to: moment) ?? moment.addingTimeInterval(-86400)
        let fact = catalog.fact(
            forHours: snapshot.hoursSmokeFree,
            reachedAfter: snapshot.hoursSmokeFree - moment.timeIntervalSince(dayBefore) / 3600)
        let tip = catalog.dailyTip(dayNumber: dayNumber, triggers: triggers, beforeQuit: false, language: language)
        let task = CoachTask.morning(snapshot: snapshot, profile: projected, fact: fact, tip: tip)
        guard allowAI else {
            return MorningMessage(date: day, text: coach.templateReply(for: task).text, isAIGenerated: false)
        }
        var reply: CoachReply?
        for await event in coach.run(task) {
            if case .finished(let finished) = event { reply = finished }
        }
        guard let reply, !reply.text.isEmpty else {
            return placeholderMessage(day: day)
        }
        return MorningMessage(date: day, text: reply.text, isAIGenerated: reply.source == .ai)
    }

    // MARK: - Auto refresh

    /// Refreshes on foreground and on profile changes, debounced to one run per burst.
    func bindAutoRefresh(foreground: AnyPublisher<Void, Never>, profileChanges: AnyPublisher<QuitProfile, Never>) {
        // Combine ↔ async: two long-lived event streams (foreground notification and profile changes)
        // must be merged and debounced in time, which Combine does in one pipeline; the sink then
        // hops into async/await, because `refresh` suspends on the stores and the model.
        cancellables = [
            foreground
                .merge(with: profileChanges.map { _ in () })
                .debounce(for: debounceInterval, scheduler: debounceScheduler)
                .sink { @Sendable [weak self, clock] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        // Never loads the model itself: AI messages only once SOS or the check-in loaded it.
                        await self.refresh(now: clock(), allowAI: self.coach.isWarm)
                    }
                },
        ]
    }

    // MARK: - Background refresh

    /// Call once during launch, before the app finishes launching.
    func registerBackgroundRefresh() {
        let handler = makeLaunchHandler(scheduleNext: { [weak self] in self?.scheduleBackgroundRefresh() })
        // `using: nil` runs the launch handler on a background queue. The closure is explicitly
        // `@Sendable`: the SDK parameter is not, so a closure written in this @MainActor method would
        // otherwise be inferred main-actor-isolated and trap on its entry executor check.
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.backgroundTaskIdentifier, using: nil) { @Sendable task in
            handler(task)
        }
    }

    /// The BGTask launch handler, built so tests can run it off the main actor.
    nonisolated func makeLaunchHandler(
        scheduleNext: @escaping @Sendable () -> Void
    ) -> @Sendable (any BackgroundTaskProtocol) -> Void {
        { @Sendable [weak self] task in
            let completion = BackgroundTaskCompletion(task)
            guard let self else {
                completion.finish(success: false)
                return
            }
            // Queue the next run first, as Apple recommends, so it survives an expiration.
            scheduleNext()
            // The expiration handler is set synchronously, before any suspension.
            task.expirationHandler = self.startBackgroundRefresh { completion.finish(success: $0) }
        }
    }

    /// Starts a template-only refresh and returns the expiration handler. `complete` is called exactly
    /// once: with `true` when the work finishes, or with `false` at expiration, which also cancels the work.
    nonisolated func startBackgroundRefresh(complete: @escaping @Sendable (Bool) -> Void) -> @Sendable () -> Void {
        let once = OneShot(complete)
        let clock = self.clock
        // The BGTask launch handler is not async, so the refresh runs in a Task; the handler returned
        // below is what lets the system's expiration stop it.
        let work = Task { @MainActor [weak self] in
            await self?.refresh(now: clock(), allowAI: false)
            once.fire(!Task.isCancelled)
        }
        return {
            work.cancel()
            once.fire(false)
        }
    }

    /// Asks the system for a refresh at least 12 hours from now (the system picks the actual time).
    nonisolated func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = clock().addingTimeInterval(12 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Self.log.error("Background refresh request failed: \(String(describing: error))")
        }
    }
}

/// Runs its action at most once, whichever caller comes first.
final class OneShot: Sendable {
    private let action: @Sendable (Bool) -> Void
    private let fired = Mutex(false)

    init(_ action: @escaping @Sendable (Bool) -> Void) { self.action = action }

    func fire(_ success: Bool) {
        let first = fired.withLock { fired -> Bool in
            defer { fired = true }
            return !fired
        }
        if first { action(success) }
    }
}

/// The part of `BGTask` the launch handler uses, so it can be driven by a fake in tests.
protocol BackgroundTaskProtocol: AnyObject {
    var expirationHandler: (() -> Void)? { get set }
    func setTaskCompleted(success: Bool)
}

extension BGTask: BackgroundTaskProtocol {}

/// `BGTask` is not `Sendable`; `setTaskCompleted` is documented as callable from any thread.
private struct BackgroundTaskCompletion: @unchecked Sendable {
    let task: any BackgroundTaskProtocol
    init(_ task: any BackgroundTaskProtocol) { self.task = task }
    func finish(success: Bool) { task.setTaskCompleted(success: success) }
}
