# Warm redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give every screen the approved "calm and warm" look (direction A) from one shared style, in light and dark, with no change to text or behavior.

**Architecture:** A small design system in `Unlit/DesignSystem/` holds the color tokens (dynamic light/dark), type styles, spacing and reusable pieces (card, mini card, section label, primary button style, progress track). Each screen swaps its system materials, `.tint`, ad-hoc fonts and `OnboardingStyle` for these. The only logic added is a display value for the Home milestone bar.

**Tech Stack:** Swift 6, SwiftUI (iOS 26), Swift Testing, XcodeGen.

**Spec:** `docs/specs/2026-12-08-warm-redesign-design.md` (mockup of record: `.superpowers/brainstorm/*/content/dark-mode.html`)

## Global Constraints

- Colors exactly as the spec table (light / dark). Allowed: small shifts only to reach contrast.

  | Token | Light | Dark |
  |---|---|---|
  | `background` | `#F6F1E9` | `#1E1B17` |
  | `card` | `#FFFDF8` | `#2A2621` |
  | `miniCard` | `#E7EFE9` | `#23302B` |
  | `primary` | `#2F5D50` | `#9CCBB6` |
  | `onPrimary` | `#FFFFFF` | `#14231D` |
  | `textPrimary` | `#2B2A26` | `#EFE8DC` |
  | `textSecondary` | `#5C574D` | `#BDB4A4` |
  | `label` | `#9A9284` | `#8C8475` |
  | `accentWarm` | `#C98A5B` | `#C98A5B` (or lighter) |
  | `track` | `#E3DDD2` | `#3A352E` |
  | `urgent` | warm red | warm red, distinct from `primary` and `accentWarm` |

- Contrast at least WCAG AA: 4.5:1 for body text, 3:1 for large text and for the filled button label.
- Serif ("New York", `design: .serif`) only for the headline numbers (days, money saved, not smoked) and quotes (morning message, reasons). Everything else is SF Pro. All sizes scale with Dynamic Type (`@ScaledMetric` or text styles), with no fixed point sizes.
- Section labels are rendered uppercase with letter spacing via `.textCase(.uppercase)`. Localized strings and keys are unchanged. `LocalizationTests` passes untouched.
- Card corner radius 22, mini card 20, primary button 20 with min height 50. Spacing scale 4/8/12/16/24/32. Screen side padding 20.
- `primary` is the app-wide tint (tab bar, navigation, onboarding). `OnboardingStyle` is deleted.
- Terracotta (`accentWarm`) only for achievements and progress. `urgent` only on the emergency-service card. The SOS button, "I smoked" and the breathing circle are `primary`.
- System chrome stays system (Liquid Glass tab and navigation bars, keyboard toolbar). Lists (Settings, About, Licenses, SlipSheet) stay `Form`/`List`, with `background` behind them and `card` row backgrounds.
- No new strings, no new dependencies, no change to flows or view model logic, apart from Task 2's display value.
- Reduce Motion is honored as today.

## Review Focus

1. Largest accessibility text size on Home. The serif day count and the two mini cards must wrap or stack, not clip. Pinned by Task 2's Dynamic Type screenshot step.
2. Dark mode with terracotta on `card`. The progress bar and any terracotta text must stay visible. Pinned by Task 1's contrast test (`accentWarm` vs `card`, 3:1).
3. Emergency card next to sage and terracotta. It must still read as urgent at a glance, in both modes. Pinned by Task 4's screenshot step and the contrast test for `urgent`.
4. Settings `Form` in dark mode. Rows must not fall back to system grey-on-black. Pinned by Task 5's dark screenshot.
5. A quit date in the future (preparation state). `PreparationView` must also be restyled, not left on the old look. Pinned by Task 2's screenshot of the preparing Home.

---

### Task 1: Design system, app tint, and a way to screenshot past the paywall

**Files:**
- Create: `Unlit/DesignSystem/Theme.swift` (colors, spacing, radii), `Unlit/DesignSystem/ThemeComponents.swift` (view modifiers and styles), `UnlitTests/DesignSystem/ThemeContrastTests.swift`
- Modify: `Unlit/App/RootView.swift` (`.tint(Theme.Colors.primary)`), `Unlit/Features/Onboarding/OnboardingFlowView.swift` (delete `OnboardingStyle`, replace its uses in onboarding and paywall with `Theme.Colors.primary`), `Unlit/App/AppEnvironment.swift` (DEBUG only: launch argument `-UnlitUnlocked` gives `UnlockedSubscriptions()`)
- Run `xcodegen generate` after adding files.

**Interfaces (produced):**
```swift
enum Theme {
    enum Colors {   // each is Color(light:dark:) built on UIColor { traits in ... }
        static let background, card, miniCard, primary, onPrimary, textPrimary, textSecondary,
                   label, accentWarm, track, urgent: Color
        static let all: [(name: String, color: Color)]          // for tests
    }
    enum Spacing { static let xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0, screen = 20.0 }
    enum Radius { static let card = 22.0, mini = 20.0, button = 20.0 }
}
extension Color { init(light: UIColor, dark: UIColor) }
extension View {
    func warmCard() -> some View          // padding l, card background, Radius.card
    func warmMiniCard() -> some View      // padding m, miniCard background, Radius.mini
    func warmScreenBackground() -> some View  // background ignoring safe area; for lists also .scrollContentBackground(.hidden)
    func warmListRow() -> some View       // .listRowBackground(Theme.Colors.card)
}
struct SectionLabel: View { init(_ text: String) }               // caption, uppercase, tracking, label color
struct WarmPrimaryButtonStyle: ButtonStyle                         // filled primary, onPrimary text, min height 50
struct ProgressTrack: View { init(fraction: Double) }              // 6 pt track, accentWarm fill, accessibility value in %
extension Font { static func serifNumber(_ style: Font.TextStyle) -> Font; static let quote: Font }  // serif, scales
```

- [ ] Write `ThemeContrastTests`:
  - `textPairs_meetAA_inLightAndDark`: for both `UITraitCollection(userInterfaceStyle: .light/.dark)`, check `textPrimary`, `textSecondary` and `primary` on `background`, `card` and `miniCard` reach ≥ 4.5. Check `onPrimary` on `primary` ≥ 4.5, and `label` on `background`/`card` ≥ 3.0.
  - `accents_visibleOnCards`: `accentWarm` vs `track` and vs `card` ≥ 3.0, and `urgent` vs `card` ≥ 3.0, in both modes.
  - `lightAndDark_differ`: every token except `accentWarm` resolves differently in the two modes.
  - Contrast follows WCAG 2.x relative luminance.
- [ ] Run it and see it fail (no `Theme`).
- [ ] Implement `Theme`, the components and the root tint. Delete `OnboardingStyle`. Adjust a hex value only if a contrast test fails, and note it in a comment.
- [ ] Full suite: `xcodebuild test -project Unlit.xcodeproj -scheme Unlit -destination 'id=72E4C915-62B5-4C0A-A9A8-A2A5F7A6AE2F'`. Expected: all pass.
- [ ] Commit.

### Task 2: Home (progress, preparation, recovery timeline, slip sheet)

**Files:**
- Modify: `Unlit/Content/ContentCatalog.swift` (`func milestoneProgress(afterHours: Double) -> Double?`), `Unlit/Features/Home/HomeViewModel.swift` (`private(set) var milestoneProgress: Double?`, set next to `nextFact`), `HomeView.swift`, `PreparationView.swift`, `RecoveryTimelineView.swift`, `SlipSheet.swift`
- Test: `UnlitTests/Content/ContentCatalogTests.swift`, `UnlitTests/Features/HomeViewModelTests.swift`

**Interfaces:**
- Consumes Task 1's `Theme`, `warmCard`, `warmMiniCard`, `SectionLabel`, `ProgressTrack`, `Font.serifNumber`, `Font.quote`, `WarmPrimaryButtonStyle`.
- `milestoneProgress(afterHours:)` returns (hours − previous milestone) / (next − previous), clamped to 0...1. "Previous" is 0 before the first fact. It returns `nil` when there is no next fact.

- [ ] Failing tests:
  - `milestoneProgress_betweenFacts`: halfway between two facts gives 0.5.
  - `milestoneProgress_beforeFirstFact_countsFromZero`.
  - `milestoneProgress_afterLastFact_isNil`.
  - `homeViewModel_publishesMilestoneProgress`: it is set together with `nextFact`.
- [ ] Implement the catalog function and the view model property.
- [ ] Restyle the Home layout per the mockup: warm background, large serif day count in `primary`, caption and hours in `textSecondary`, two `warmMiniCard` stats with serif numbers, a `warmCard` morning message in `Font.quote`, and a `warmCard` "Next milestone" with `SectionLabel` and `ProgressTrack`. Then the SOS button in `WarmPrimaryButtonStyle` and "I smoked" as a bordered `primary` button. No greeting. `PreparationView`, `RecoveryTimelineView` (reached milestones in `accentWarm`) and `SlipSheet` use the same pieces.
- [ ] Full suite. Expected: all pass.
- [ ] Screenshots on the iPhone 17 simulator, launched with `xcrun simctl launch <udid> com.lumolab.unlit -UnlitUnlocked` after onboarding:
  - light and dark (`xcrun simctl ui <udid> appearance dark`);
  - the preparing Home (quit date in the future);
  - `xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`, where nothing may clip.
- [ ] Commit.

### Task 3: Onboarding and paywall

**Files:**
- Modify: `Unlit/Features/Onboarding/OnboardingFlowView.swift` (`OnboardingPage`, `PrimaryButton`, `HintText`), `PhaseView.swift`, `QuitDateView.swift`, `SmokingHabitsView.swift`, `ReasonsView.swift`, `TriggersView.swift`, `NotificationsView.swift`, `ModelDownloadView.swift`, `Unlit/Features/Paywall/PaywallView.swift`

- [ ] `OnboardingPage` gets the warm background and `textPrimary`/`textSecondary`. Its footer bar keeps `.bar` (system glass). `PrimaryButton` uses `WarmPrimaryButtonStyle` (disabled is still visibly disabled). Choice rows (phase, triggers, paywall offers) become `warmCard` rows with a `primary` border and checkmark when selected. Text fields keep a visible border on `card`. The paywall's "Best value" badge uses `accentWarm`.
- [ ] Full suite. Expected: all pass.
- [ ] Screenshots of every onboarding step and the paywall, in light and dark.
- [ ] Commit.

### Task 4: SOS, breathing, check-in, crisis and emergency cards

**Files:**
- Modify: `Unlit/Features/SOS/SOSView.swift`, `BreathingView.swift`, `Unlit/Features/CheckIn/CheckInView.swift`, `Unlit/Features/Shared/CrisisCardView.swift` (contains `CrisisCardView` and `EmergencyCardView`)

- [ ] Both screens get the warm background. Chat bubbles: coach on `card`, person on `miniCard`. The breathing circle is `primary`, and Reduce Motion behavior is unchanged. The check-in input sits on `card` with a `WarmPrimaryButtonStyle` save button.
- [ ] `CrisisCardView` becomes a `warmCard` with a `primary` call button. `EmergencyCardView` keeps a filled `urgent` call button and an `urgent`-tinted card edge, so it stays the one alarming element.
- [ ] Full suite. Expected: all pass.
- [ ] Screenshots of SOS (with the emergency card visible) and the check-in, in light and dark.
- [ ] Commit.

### Task 5: Settings, About, Licenses, tab bar, and final sweep

**Files:**
- Modify: `Unlit/Features/Settings/SettingsView.swift`, `AboutView.swift`, `OpenSourceLicensesView.swift`, `Unlit/App/MainTabsView.swift` (only if the root tint does not reach the tabs)

- [ ] Every `Form`/`List` gets `.warmScreenBackground()` and `.warmListRow()` on its rows. Section headers become `SectionLabel`. Footers use `textSecondary`.
- [ ] Sweep: `grep -rnE "thinMaterial|systemGroupedBackground|secondarySystemGroupedBackground|Color\(red|OnboardingStyle|\.tint\(\.red\)" Unlit --include='*.swift' | grep -v ModelLab` returns nothing. Anything left must carry a one-line comment saying why.
- [ ] Full suite. Expected: all pass.
- [ ] Screenshots of Settings, About and Licenses in light and dark, plus the tab bar.
- [ ] Commit.
