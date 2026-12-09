# Apple Intelligence Coach Model Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On iPhones where Apple Intelligence is ready, the coach runs on Apple's on-device model and onboarding offers no 3.5 GB download; every other phone keeps today's Gemma flow.

**Architecture:** A new `AppleCoachModel` implements the existing `CoachModel` protocol with the Foundation Models framework. `AppleIntelligenceStatus` is read once at launch and injected; `AppEnvironment.live()` picks Apple's model or today's Gemma chain from it, and the coordinator, onboarding and Settings read the same status to decide on warm-up, download and copy.

**Tech Stack:** Swift 6, SwiftUI, FoundationModels (iOS 26), Swift Testing, Combine (existing download state).

**Spec:** `docs/specs/2026-12-09-apple-foundation-models-design.md`

## Global Constraints

- iOS deployment target 26.0; Swift 6 strict concurrency.
- Only the on-device `SystemLanguageModel.default`. Never Private Cloud Compute, never a server.
- The model is picked once at launch; no switching while the app runs.
- `SafetyFilter`, `CrisisDetector` and `MedicalDetector` stay in front of either model (they live in `CoachService`, which does not change).
- Every new user-facing string in EN/DE/FR/ES/IT, informal address (du / tu / tú / tu). Edit `Localizable.xcstrings` as text; never re-serialize it.
- Test command (full suite): `xcodebuild test -project Unlit.xcodeproj -scheme Unlit -destination 'id=72E4C915-62B5-4C0A-A9A8-A2A5F7A6AE2F'`. One test run at a time; never touch simulator E4D92D3D.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never push.

## Review Focus

1. Apple's model refuses (guardrail violation) or fails mid-reply on a craving, crisis or health message → the person gets a template reply, never an empty or half reply (`CoachService` fallback, covered by Task 1's error test).
2. A stream snapshot that does not extend the previous one (rewrite) → no duplicated or garbled text in the reply.
3. Gemma files still on disk while Apple's model is in use → launch does not resume an old Gemma download, and deleting the Gemma files in Settings does not unload the coach.
4. Locked app (no trial or subscription) with Apple ready → no model warm-up, the same rule as Gemma today.
5. Apple Intelligence `preparing` or `turnedOff` → no warm-up of Apple's model, and onboarding never stalls on the model step.

---

### Task 1: Apple Intelligence status and `AppleCoachModel`

**Files:**
- Create: `Unlit/Coach/AppleIntelligenceStatus.swift`
- Create: `Unlit/Coach/AppleCoachModel.swift`
- Test: `UnlitTests/Coach/AppleIntelligenceStatusTests.swift`, `UnlitTests/Coach/AppleCoachModelTests.swift`

**Interfaces:**
- Produces:
  - `enum AppleIntelligenceStatus: Equatable, Sendable { case ready, preparing, turnedOff, unsupported }`
  - `init(_ availability: SystemLanguageModel.Availability)`: `.available` → `.ready`; `.unavailable(.modelNotReady)` → `.preparing`; `.unavailable(.appleIntelligenceNotEnabled)` → `.turnedOff`; `.unavailable(.deviceNotEligible)` and any unknown reason → `.unsupported`.
  - `static var current: AppleIntelligenceStatus` (reads `SystemLanguageModel.default.availability`).
  - `var offersGemmaDownload: Bool` (true for `turnedOff` and `unsupported`).
  - `final class AppleCoachModel: CoachModel` with `init()`.
  - `enum SnapshotDeltas { static func pieces(_ snapshots: AsyncThrowingStream<String, Error>) -> AsyncThrowingStream<String, Error> }`: for each snapshot that extends the previous one, yields only the new suffix; a snapshot that does not extend it yields nothing and becomes the new baseline; errors pass through.

- [ ] **Step 1: Write the failing tests**

`AppleIntelligenceStatusTests`: one `@Test` per mapping above (four cases), plus `offersGemmaDownload` is false for `.ready` and `.preparing` and true for `.turnedOff` and `.unsupported`.

`AppleCoachModelTests`:
- `pieces_growingSnapshots_yieldsSuffixes`: snapshots `["Hi", "Hi there", "Hi there."]` → pieces `["Hi", " there", "."]`.
- `pieces_repeatedSnapshot_yieldsNothingNew`: `["Hi", "Hi"]` → `["Hi"]`.
- `pieces_rewrite_doesNotDuplicate`: `["Hello", "Hi", "Hi you"]` → `["Hello", " you"]` (the rewrite becomes the baseline).
- `pieces_error_passesThrough`: a stream that yields `"Hi"` then throws → the pieces stream yields `"Hi"` and then throws the same error.

- [ ] **Step 2: Run them to verify they fail**

Run: the test command with `-only-testing:UnlitTests/AppleIntelligenceStatusTests -only-testing:UnlitTests/AppleCoachModelTests`
Expected: build fails, `AppleIntelligenceStatus` / `SnapshotDeltas` not found.

- [ ] **Step 3: Implement**

`AppleCoachModel`:
- `stream(system:user:maxTokens:)`: a new `LanguageModelSession(instructions: system)` per call, `streamResponse(to: user, options: GenerationOptions(maximumResponseTokens: maxTokens))`, map each snapshot to its `content` string, pass through `SnapshotDeltas.pieces`.
- Cancelling the consumer cancels the generating task.
- `load()` checks `SystemLanguageModel.default.isAvailable` and throws if not, then prewarms a session.
- `unload()` drops the prewarmed session.
- `waitUntilIdle()` is the protocol's default.

- [ ] **Step 4: Run them to verify they pass**

Same command. Expected: PASS.

- [ ] **Step 5: Pin the fallback (Review Focus 1)**

In `UnlitTests/Coach/CoachServiceTests.swift`, check that a test exists where the model's stream throws after yielding part of a reply and the result is a template reply. If none exists, add `reply_modelThrowsMidStream_fallsBackToTemplate` using `ScriptedCoachModel`. Run `-only-testing:UnlitTests/CoachServiceTests`. Expected: PASS.

- [ ] **Step 6: Commit**

`git add Unlit/Coach/AppleIntelligenceStatus.swift Unlit/Coach/AppleCoachModel.swift UnlitTests/Coach/` → `feat(coach): Apple Intelligence model behind CoachModel`

### Task 2: Pick the model at launch; warm-up and download follow the status

**Files:**
- Modify: `Unlit/App/AppEnvironment.swift`, `Unlit/Coordinators/AppCoordinator.swift`
- Test: `UnlitTests/Coordinators/CoordinatorTests.swift`

**Interfaces:**
- Consumes: `AppleIntelligenceStatus`, `AppleCoachModel` (Task 1).
- Produces: `AppEnvironment.appleIntelligence: AppleIntelligenceStatus` (init parameter, default `.unsupported`).

- [ ] **Step 1: Write the failing tests** (extend the fakes with call counters if they lack them)

- `appleReady_launch_warmsUpWithoutDownloadState`: environment with `appleIntelligence: .ready` and a download fake that never reports `.ready`. After `start()` with a saved profile and an active subscription, the scripted model's `load` was called once and `resumeIfNeeded` was never called.
- `appleReady_locked_noWarmUp`: same, but the subscription is inactive → `load` was never called.
- `applePreparing_launch_noWarmUp_noResume`: `appleIntelligence: .preparing` → `load` and `resumeIfNeeded` were never called.
- `appleTurnedOff_launch_behavesAsToday`: `appleIntelligence: .turnedOff` → `resumeIfNeeded` is called as today.

- [ ] **Step 2: Run them to verify they fail**

Run: `-only-testing:UnlitTests/CoordinatorTests`. Expected: build fails (no `appleIntelligence` parameter).

- [ ] **Step 3: Implement**

- `AppEnvironment.live()`:
  - Read `AppleIntelligenceStatus.current` once.
  - `.ready` → `CoachService(model: AppleCoachModel(), …)`. Otherwise today's ready-gated, memory-gated MLX chain, unchanged.
  - Pass the status into the environment.
  - `deviceFitsModel` becomes `fits || status == .ready`.
- `AppCoordinator`:
  - Every `resumeIfNeeded()` call (launch, unlock, foreground) runs only when `appleIntelligence.offersGemmaDownload`.
  - `startModelWarmUp()`: when `.ready`, calls `coach.prepare()` directly, behind the same locked guard. When `.preparing`, it does nothing. Otherwise it behaves as today.

- [ ] **Step 4: Run them to verify they pass**

Same command. Expected: PASS.

- [ ] **Step 5: Commit** — `feat(coach): use Apple Intelligence when it is ready at launch`

### Task 3: Onboarding model step

**Files:**
- Modify: `Unlit/Features/Onboarding/OnboardingViewModel.swift`, `Unlit/Features/Onboarding/ModelDownloadView.swift`, `Unlit/Coordinators/AppCoordinator.swift` (pass the status), `Unlit/Resources/Localizable.xcstrings`
- Test: `UnlitTests/Features/OnboardingViewModelTests.swift`

**Interfaces:**
- Consumes: `AppEnvironment.appleIntelligence` (Task 2).
- Produces: `OnboardingViewModel.init(…, appleIntelligence: AppleIntelligenceStatus = .unsupported, …)` and `let appleIntelligence: AppleIntelligenceStatus`.

- [ ] **Step 1: Write the failing tests**

- `appleReady_flow_neverStartsDownload`: go through to the notifications step with an active subscription → the download fake's `start` count is 0.
- `applePreparing_flow_neverStartsDownload`: same → 0.
- `appleTurnedOff_flow_startsDownload`: same → 1.
- `appleReady_modelStep_canContinue`: `canContinue(from: .modelDownload)` is true.

- [ ] **Step 2: Run them to verify they fail**

Run: `-only-testing:UnlitTests/OnboardingViewModelTests`. Expected: build fails.

- [ ] **Step 3: Implement**

- `startDownloadIfNeeded()` returns early unless `appleIntelligence.offersGemmaDownload`. `retryDownload()` does the same.
- `ModelDownloadView` content by status, with this exact EN copy:
  - `.ready`:
    - Title "Your coach is ready".
    - Subtitle "Your coach uses Apple Intelligence, which is already on your iPhone. Nothing to download, and everything stays on your phone."
    - Card: the checkmark label "Your coach is ready."
    - Button "Continue".
  - `.preparing`:
    - Title "Getting your coach ready".
    - Subtitle "Apple Intelligence is still getting ready on your iPhone. Until then your coach uses short ready-made messages. Open Unlit again once it's done."
    - No card.
    - Button "Continue".
  - `.turnedOff`: today's screen, with the hint "Or turn on Apple Intelligence in Settings, and you won't need this download." added below the progress.
  - `.unsupported`: today's screen, unchanged.
- Add the new strings to the catalog with DE/FR/ES/IT translations in informal address.

- [ ] **Step 4: Run tests**

Run `-only-testing:UnlitTests/OnboardingViewModelTests -only-testing:UnlitTests/LocalizationTests -only-testing:UnlitTests/InformalAddressTests`. Expected: PASS.

- [ ] **Step 5: Commit** — `feat(onboarding): no download when Apple Intelligence runs the coach`

### Task 4: Settings model section

**Files:**
- Modify: `Unlit/Features/Settings/SettingsViewModel.swift`, `Unlit/Features/Settings/SettingsView.swift`, `Unlit/App/MainTabsView.swift` (pass the status), the string catalog
- Test: `UnlitTests/Features/SettingsViewModelTests.swift`

**Interfaces:**
- Consumes: `AppEnvironment.appleIntelligence`.
- Produces: `SettingsViewModel.init(…, appleIntelligence: AppleIntelligenceStatus = .unsupported, …)`, `let appleIntelligence`, `var offersDownload: Bool`.

- [ ] **Step 1: Write the failing tests**

- `appleReady_offersNoDownload`: `offersDownload` is false. `downloadModel()` does not call the download fake's `start`.
- `applePreparing_offersNoDownload`: same.
- `appleTurnedOff_offersDownload`: `offersDownload` is true.
- `appleReady_deleteGemmaFiles_doesNotUnloadCoach`: model state `.ready(url)`. After `deleteModel()` and awaiting `unloadTask`, the `unloadModel` closure was never called, while `deleteModel` on the fake was called once (Review Focus 3).

- [ ] **Step 2: Run them to verify they fail**

Run: `-only-testing:UnlitTests/SettingsViewModelTests`. Expected: build fails.

- [ ] **Step 3: Implement**

- `offersDownload = appleIntelligence.offersGemmaDownload`. `downloadModel()` returns early when it is false.
- `deleteModel()` skips the unload when `appleIntelligence == .ready`.
- `modelSection`:
  - `.ready`: the line "Uses Apple Intelligence on this device." A Gemma delete row shows only if `modelState` is `.ready` (old files).
  - `.preparing`: "Apple Intelligence is still getting ready. Open Unlit again once it's done."
  - `.turnedOff`: today's rows plus the hint from Task 3.
  - `.unsupported`: today's rows.
- Add the new strings with translations.

- [ ] **Step 4: Run tests**

Run `-only-testing:UnlitTests/SettingsViewModelTests -only-testing:UnlitTests/LocalizationTests -only-testing:UnlitTests/InformalAddressTests`. Expected: PASS.

- [ ] **Step 5: Commit** — `feat(settings): show which model the coach uses`

### Task 5: Real run, docs, full suite

**Files:**
- Modify: `docs/device-checklist.md`

- [ ] **Step 1: Run the app with Apple Intelligence**

Build and install on the iPhone 17 simulator. Launch with `-UnlitUnlocked -UnlitDemo`, and also once through onboarding.
- If the Mac has Apple Intelligence on, the status is `.ready`: send an SOS message and expect a streamed reply that is not a template. Screenshot onboarding's model step and Settings.
- If the status is not `.ready`, screenshot the state the app shows. Note in the ledger that the `.ready` path was checked by unit tests only.

- [ ] **Step 2: Device checklist**

Add to `docs/device-checklist.md`:
- iPhone 15 Pro or newer with Apple Intelligence on: no download in onboarding, and SOS replies stream.
- Apple Intelligence off: today's download, with the new hint.
- iPhone 14: exactly today's flow.

- [ ] **Step 3: Full suite**

Run the full test command. Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 4: Commit** — `docs: device checks for Apple Intelligence`
