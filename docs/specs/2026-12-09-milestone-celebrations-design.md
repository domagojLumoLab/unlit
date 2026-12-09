# Milestone celebrations — design

Status: approved by the owner on 2026-12-09.

## Intent

The first days without cigarettes are the hardest, and the person should feel it when they get through
an important stretch. When a milestone passes (24 hours, 3 days, a week …), Unlit tells them with a
notification at that moment, and the next time they open the app it celebrates with them. A list shows
what they have reached and what comes next.

## Goals

- Eight milestones, counted from `QuitProfile.streakStart`: 24 hours, 3 days, 1 week, 2 weeks,
  1 month (30 days), 3 months (90 days), 6 months (180 days), 1 year (365 days).
- A local notification at the moment a milestone passes.
- A full-screen celebration in the app when it is opened after a milestone passed and was not yet
  celebrated.
- A "Your milestones" list: reached ones with their date, the next one with how long is left, later ones
  shown but not reached.
- The list is reachable from Settings (owner's wish) and from Home.
- A Settings toggle for milestone notifications, next to the morning message and evening reminder.

## Non-goals

- No challenges or tasks to tick off. The owner said none are needed.
- No AI-written celebration text. The texts are fixed and translated.
- No sharing, badges or streak comparisons.

## Anti-goals

- A celebration must never feel like pressure or shame. After a slip there is no "you lost your streak".
- No celebration for a time the person did not actually go without smoking.

## Approaches

1. **Pre-scheduled local notifications plus a celebration on open (chosen).** When the streak start is
   set or changes, Unlit schedules the eight notifications at once. iOS delivers them on time even if
   the app is never opened. The app remembers the last milestone it celebrated and shows the newest
   one it has not celebrated yet when it opens. It works with no network and no background time.
2. **Background refresh posts the notifications.** Rejected: iOS runs it when it chooses, sometimes
   hours late, so "24 hours" would not arrive on time.
3. **Celebration in the app only, no notification.** Rejected by the owner (option B).

## Behaviour decided with the owner

- Option A: the notification arrives when the milestone passes, and the celebration waits in the app.
- Milestones only, no challenges.

## Builder's calls (made by me, the owner can change them)

- **Slips.** With "Start the count again" the streak start moves, so pending milestone notifications are
  removed and scheduled again from the new start. Celebrations count again from the start, and reaching
  24 hours again is celebrated again. With "Keep counting and log it" nothing changes.
- **Several passed at once.** If several milestones passed since the last celebration (the app was not
  opened), only the newest is celebrated. The list still shows them all as reached.
- **First launch with a quit date in the past.** The newest milestone already passed is celebrated once
  after onboarding. Older ones show as reached, without their own celebration.
- **Quitting on a future date** (`phase == .preparing`): no milestones until the quit date. The
  notifications are scheduled from the quit date.
- **Night.** If a milestone falls between 22:00 and 08:00, its notification comes at 08:00 instead. The
  celebration in the app is not affected.
- **Notifications off** (toggle or iOS permission): only the celebration in the app and the list.
- **Celebration content.** A title ("Your first day without a cigarette!"), one sentence about what the
  body is doing by now (from `RecoveryFacts.json`, the newest fact reached), money saved and
  cigarettes not smoked, and one "Continue" button. Calm warm animation, respecting Reduce Motion. A
  milestone reached again after a restart gets a gentler line ("A first day again, and it counts.").
- **Text.** Fixed strings in EN/DE/FR/ES/IT, informal address, in `Localizable.xcstrings`.
- **What "reached" means.** Stored per streak start, so a restart begins a new set. Reached
  milestones of earlier streaks are not shown.

## Left to the builder

The celebration's visual design within the warm theme, the exact notification wording, the storage
details, and where on Home the entry point sits.
