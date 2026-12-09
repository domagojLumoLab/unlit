# Milestone Celebrations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Celebrate eight smoke-free milestones with a notification at the right moment, a full-screen celebration in the app, and a list reachable from Home and Settings.

**Architecture:** A pure `MilestoneSchedule` computes milestones from the streak start. `MilestoneNotifier`, modelled on `EveningReminder`, pre-schedules local notifications under the `milestone-` prefix. `HomeViewModel` detects an uncelebrated milestone on every clock tick, and HomeView presents it. `MilestoneMemory` (UserDefaults) remembers the last celebrated milestone per streak start.

**Tech Stack:** Swift 6, SwiftUI, Combine, Swift Testing, XcodeGen (`project.yml`), `Localizable.xcstrings`.

**Spec:** `docs/specs/2026-12-09-milestone-celebrations-design.md`

## Global Constraints

- Milestones, in hours from the milestone start: 24, 72, 168, 336, 720, 2160, 4320, 8760.
- Milestone start: `streakStart` when `phase == .quit`; the quit date when `phase == .preparing(quitDate:)`.
- Notification ids start with `milestone-`. Locked app (no subscription): none pending.
- A milestone moment between 22:00 and 08:00 local time is notified at 08:00 (the same morning, or the next morning when it falls after 22:00). The in-app celebration is not shifted.
- Only milestones whose delivery date is after `now` are scheduled.
- Several passed since the last celebration: only the newest is celebrated.
- Texts are fixed strings in EN/DE/FR/ES/IT with informal address (du/tu/tú/tu), added to `Unlit/Resources/Localizable.xcstrings` as text.
- New files need `xcodegen generate -q`, and the regenerated `Unlit.xcodeproj/project.pbxproj` is committed.
- Test command: `xcodebuild test -project Unlit.xcodeproj -scheme Unlit -destination 'id=72E4C915-62B5-4C0A-A9A8-A2A5F7A6AE2F'`. A single suite adds `-only-testing:UnlitTests/<Suite>`. Run one at a time.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never push.

## Review Focus

1. A milestone passes while the SOS or slip cover is open: the celebration appears once that cover closes. It is not lost and not marked as celebrated unseen.
2. A restart slip after milestone notifications were scheduled removes the old ones, so no "1 week" notification arrives for a streak that was reset.
3. A locked app has no pending `milestone-` notifications, and unlocking schedules them again.
4. A quit date a year back, entered in onboarding, gives exactly one celebration ("1 year") and schedules no notifications for past milestones.
5. Turning the Settings toggle off removes the pending notifications. Turning it on adds them again, and the in-app celebration still happens with the toggle off.

---

### Task 1: Milestones and their schedule

**Files:**
- Create: `Unlit/Domain/Milestone.swift` (`Milestone`, `MilestoneSchedule`, `MilestoneMemory`)
- Test: `UnlitTests/Domain/MilestoneTests.swift`

**Interfaces:**
- Produces:
  - `enum Milestone: Int, CaseIterable, Comparable, Sendable { case day1, day3, week1, week2, month1, month3, month6, year1 }` with `var hours: Double`, `var name: String` (localized short name: "24 hours", "3 days", "1 week", "2 weeks", "1 month", "3 months", "6 months", "1 year"), and `var celebrationTitle: String` (localized, see Step 3).
  - `enum MilestoneSchedule`:
    - `static func start(of profile: QuitProfile) -> Date?`
    - `static func date(of milestone: Milestone, from start: Date) -> Date`, which is `start + hours*3600`.
    - `static func reached(from start: Date, now: Date) -> [Milestone]`, ascending.
    - `static func deliveryDate(of milestone: Milestone, from start: Date, calendar: Calendar) -> Date`, with the night shift.
    - `static func isRepeat(_ profile: QuitProfile) -> Bool`: true when `savingsAccrualStart` is before `streakStart`, which means the count was restarted.
  - `struct MilestoneMemory: Sendable`:
    - `init(defaults: UserDefaults)`
    - `func lastCelebrated(for start: Date) -> Milestone?`
    - `func markCelebrated(_ m: Milestone, for start: Date)`
    - It stores one start (as `timeIntervalSince1970`) and one raw value. A different start reads as nil.
  - `static func toCelebrate(reached: [Milestone], last: Milestone?) -> Milestone?` on `MilestoneSchedule`: the newest reached milestone that is greater than `last`, otherwise nil.

- [ ] **Step 1: Write the failing tests** in `MilestoneTests` (fixed calendar: Gregorian, `TimeZone(identifier: "Europe/Zagreb")`):
  - `hours_matchTheSpec`: `Milestone.allCases.map(\.hours) == [24, 72, 168, 336, 720, 2160, 4320, 8760]`.
  - `start_quit_isStreakStart` and `start_preparing_isQuitDate`.
  - `reached_after73Hours_isDay1AndDay3`.
  - `deliveryDate_daytime_isTheMoment`: start 2026-12-01 10:00, day1 → 2026-12-02 10:00.
  - `deliveryDate_lateEvening_movesToNextMorning`: start 23:30, day1 → the next day 08:00, the day after the moment.
  - `deliveryDate_earlyMorning_movesToSameMorning`: start 03:00, day1 → 08:00 the same day as the moment.
  - `deliveryDate_exactly0800_staysAndExactly2200_moves`.
  - `toCelebrate_severalPassed_isNewest`: `toCelebrate(reached: [.day1, .day3, .week1], last: .day1) == .week1`.
  - `toCelebrate_nothingNew_isNil`.
  - `memory_otherStart_readsNil`: mark `.day3` for start A, then read start B → nil, and start A → `.day3`.
  - `isRepeat_afterRestart_true`, `isRepeat_freshQuit_false` (savingsAccrualStart == streakStart), and `isRepeat_nilAccrual_false`.
- [ ] **Step 2: Run** `... -only-testing:UnlitTests/MilestoneTests`. Expected: build fails (no `Milestone`). Run `xcodegen generate -q` first so the new test file is part of the project.
- [ ] **Step 3: Implement** `Unlit/Domain/Milestone.swift`, then run `xcodegen generate -q`. Celebration titles (EN):
  - "Your first day without a cigarette!"
  - "Three days without a cigarette!"
  - "A whole week without a cigarette!"
  - "Two weeks without a cigarette!"
  - "A month without a cigarette!"
  - "Three months without a cigarette!"
  - "Half a year without a cigarette!"
  - "A whole year without a cigarette!"

  Add all 16 strings (names and titles) with de/es/fr/it.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(milestones): milestone schedule and memory`.

### Task 2: Milestone notifications

**Files:**
- Create: `Unlit/Notifications/MilestoneNotifier.swift`
- Modify:
  - `Unlit/Notifications/ReminderSettings.swift`: `var milestonesOn: Bool` (default true) and `func setMilestonesOn(_:)`, key `ReminderSettings.milestonesOn`.
  - `Unlit/App/AppEnvironment.swift`: `let milestoneNotifier: MilestoneNotifier` and `let milestoneMemory: MilestoneMemory`, both built from the same `defaults`. The notifier is given `isEnabled: isUnlocked`.
  - `Unlit/Coordinators/AppCoordinator.swift`: call `milestoneNotifier.schedule(profile:now:)` wherever `eveningReminder.schedule()` runs (launch with a profile, unlock, finishOnboarding, foreground), and on every `environment.profileChanges` value. `lock()` adds `removeAll(prefix: MilestoneNotifier.idPrefix)`.
- Test:
  - `UnlitTests/Notifications/MilestoneNotifierTests.swift`
  - `UnlitTests/Coordinators/CoordinatorTests.swift`

**Interfaces:**
- Consumes: `MilestoneSchedule` from Task 1.
- Produces: `struct MilestoneNotifier: Sendable` with:
  - `static let idPrefix = "milestone-"`
  - `notifications`, `reminders`, `calendar`, `isEnabled`
  - `func schedule(profile: QuitProfile?, now: Date) async`: it removes the prefix first, then returns early when the app is locked, the toggle is off, permission is not `.authorized` (it never prompts), or there is no profile or start. Otherwise it adds one `add(id: "milestone-\(m.rawValue)", title: m.celebrationTitle, body: <body>, at: <full date components of deliveryDate>)` for every milestone whose delivery date is after `now`.
  - Body (EN): "Open Unlit and take a moment to celebrate it." Add it with de/es/fr/it.

- [ ] **Step 1: Write the failing tests:**
  - `MilestoneNotifierTests.schedule_freshQuit_addsAllEight`: ids are `milestone-0` to `milestone-7`.
  - `schedule_quitTenDaysAgo_addsOnlyFuture`: 4 added (month1 … year1).
  - `schedule_quitTwoYearsAgo_addsNone`.
  - `schedule_rescheduleAfterRestart_replacesOld`: the first call has start A, the second has start B. Only B's items remain.
  - `schedule_toggleOff_removesAll`.
  - `schedule_locked_addsNone`.
  - `schedule_notAuthorized_addsNone_neverPrompts`: `authorizationCalls == 0`.
  - `schedule_nightMoment_atEight`.
  - `CoordinatorTests.lock_removesMilestoneNotifications`.
  - `CoordinatorTests.profileChange_restart_reschedulesMilestones`: publish a profile with a later `streakStart`. The pending dates follow the new start.
- [ ] **Step 2: Run** `-only-testing:UnlitTests/MilestoneNotifierTests -only-testing:UnlitTests/CoordinatorTests`. Expected: build fails.
- [ ] **Step 3: Implement** the notifier, the settings flag, the environment and the coordinator wiring. Run `xcodegen generate -q`.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(milestones): notify when a milestone passes`.

### Task 3: The celebration in the app

**Files:**
- Create: `Unlit/Features/Home/MilestoneCelebrationView.swift`
- Modify:
  - `Unlit/Features/Home/HomeViewModel.swift`: new init parameter `milestones: MilestoneMemory`.
  - `Unlit/Features/Home/HomeView.swift`
  - `Unlit/App/MainTabsView.swift`: pass `environment.milestoneMemory`.
- Test: `UnlitTests/Features/HomeViewModelTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `struct MilestoneCelebration: Identifiable, Equatable` with `milestone`, `fact: String?` (from `catalog.fact(forHours: milestone.hours, language:)`), `moneySaved: Decimal`, `cigarettesNotSmoked: Int`, `isRepeat: Bool`, and `id` = milestone.
  - On `HomeViewModel`:
    - `private(set) var celebration: MilestoneCelebration?`. It is set in `recompute(at:)` when `toCelebrate(...)` is non-nil and `celebration == nil`.
    - `func dismissCelebration()`, which calls `markCelebrated` and then clears `celebration`.
    - It is marked only on dismiss, so a celebration that was never shown is never marked.
- View:
  - `HomeView` presents `.fullScreenCover(item:)` bound to `celebration`. Dismissing calls `dismissCelebration()`.
  - Content: a large title, then the fact, money saved (formatted like HomeView line 59), cigarettes not smoked, and when `isRepeat` the line "Starting again is part of quitting, and this one counts." Then a "Continue" button.
  - Warm theme. A gentle scale/opacity entrance that is skipped under Reduce Motion. VoiceOver announces the title.
  - If the coordinator's cover (SOS or slip) is up, the celebration waits: HomeView only presents it when `coordinator.sheet == nil`. Pass that condition into HomeView as a Bool.

- [ ] **Step 1: Write the failing tests** in `HomeViewModelTests`:
  - `celebration_milestonePassesWhileOpen_appears`: start at 23 h, tick to 24 h 1 min → `celebration?.milestone == .day1`.
  - `celebration_dismiss_marksAndDoesNotReturn`.
  - `celebration_quitAYearAgo_onlyYear1`.
  - `celebration_restart_celebratesDay1Again_withRepeat`: a celebrated `.week1` for the old start, then a restart → `.day1` with `isRepeat == true` after 24 h.
  - `celebration_preparing_none`.
  - `celebration_notDismissed_staysPending`: a new view model with the same memory shows it again.
- [ ] **Step 2: Run** `-only-testing:UnlitTests/HomeViewModelTests`. Expected: build fails.
- [ ] **Step 3: Implement** it. Add the repeat line and any new strings with de/es/fr/it.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(milestones): celebrate in the app`.

### Task 4: The milestones list and Settings

**Files:**
- Create: `Unlit/Features/Home/MilestonesView.swift`
- Modify:
  - `Unlit/Coordinators/Routes.swift`: `case milestones`.
  - `Unlit/App/MainTabsView.swift`: the destination.
  - Home: a "Your milestones" card under the next-milestone card that routes to `.milestones`, with `HomeViewModel.openMilestones()`.
  - `Unlit/Features/Settings/SettingsView.swift` and `SettingsViewModel.swift`:
    - a "Your milestones" row that calls `openMilestones()`;
    - a toggle "Milestone notifications" in the Reminders section, bound to `milestonesOn`. `setMilestonesOn(_:)` stores the value and calls `milestoneNotifier.schedule(profile:now:)`.
- Test:
  - `UnlitTests/Domain/MilestoneTests.swift` (rows)
  - `UnlitTests/Features/SettingsViewModelTests.swift`

**Interfaces:**
- Produces:
  - `struct MilestoneRow: Equatable { let milestone: Milestone; let state: State }` with `enum State: Equatable { case reached(Date), next(Date), later }`.
  - `static func rows(from start: Date?, now: Date) -> [MilestoneRow]` on `MilestoneSchedule`.
  - With no start, every row is `.later`.
  - A reached row's date is `date(of:from:)`.
  - Exactly one `.next` row unless all are reached.
- View: one row per milestone.
  - Reached: a check, the name and the date (`.dateTime.day().month()`).
  - Next: the name and the relative time (`Date.RelativeFormatStyle`, "in 4 days").
  - Later: the name, dimmed.
  - Accessibility value is "Reached" / "Next" / "Not yet". Reuse the `warmListRow` styling.

- [ ] **Step 1: Write the failing tests:**
  - `rows_afterFourDays_twoReachedOneNext`.
  - `rows_noStart_allLater`.
  - `rows_allReached_noNext`.
  - `SettingsViewModelTests.milestonesToggleOff_removesNotifications`.
  - `SettingsViewModelTests.milestonesToggleOn_schedules`.
- [ ] **Step 2: Run** `-only-testing:UnlitTests/MilestoneTests -only-testing:UnlitTests/SettingsViewModelTests`. Expected: build fails.
- [ ] **Step 3: Implement** it, then run `xcodegen generate -q`. Strings: "Your milestones", "Milestone notifications", "Next", plus any new ones, all with de/es/fr/it.
- [ ] **Step 4: Run** the same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(milestones): list in Home and Settings, notification toggle`.

### Task 5: Real run and device checks

- [ ] **Step 1:** Build and launch on the iPhone 17 simulator with `-UnlitUnlocked -UnlitDemo`. The demo profile is 12 days in, so expect the "1 week" celebration once. Screenshot the celebration, the list (from Home and from Settings) and the toggle. Relaunch and expect no celebration.
- [ ] **Step 2:** Add section 11 "Prekretnice" to `docs/device-checklist.md`, written in Croatian like the rest of the file, plus rows in the results table:
  - 11.1 a fresh quit: the 24 h notification arrives, and opening the app shows the celebration;
  - 11.2 the moment falls at night: the notification arrives at 08:00;
  - 11.3 a restart slip: day 1 is celebrated again with the gentle line;
  - 11.4 the toggle is off: no notification, but the celebration still shows;
  - 11.5 German/French/Spanish/Italian texts.
- [ ] **Step 3:** Run the full suite. Expected: `** TEST SUCCEEDED **`.
- [ ] **Step 4: Commit** `docs: device checks for milestone celebrations`.
