# Apple Intelligence as the coach model — design

Date: 2026-12-09 · Status: for approval

## Intent and why

On iPhones with Apple Intelligence (iPhone 15 Pro and newer) the coach uses Apple's built-in on-device model
(Foundation Models framework) instead of the 3.5 GB Gemma download. Those users get the coach right away, with
no download and no Wi-Fi. iPhone 14 and older keep today's Gemma flow unchanged. Apple's model is an addition,
not a replacement: everything still runs on the phone.

## Goals

- Phones where Apple's model is ready: the coach uses it, and onboarding offers no 3.5 GB download.
- Phones where Apple Intelligence is still getting ready: the app says so, the coach answers from templates, and
  no download is offered.
- Phones where Apple Intelligence is off: today's download flow, plus a line that turning it on skips the download.
- Phones without Apple Intelligence: exactly today's flow.

## Non-goals

- No model picker in Settings.
- No switching models while the app runs: the choice is made once at launch (owner's choice, see Approaches).
- Never Private Cloud Compute or any server: only the on-device `SystemLanguageModel`.

## Approaches

1. **Pick the model at launch (chosen by the owner).** `SystemLanguageModel.default.availability` is read once
   when the app starts. Simple; when Apple finishes getting ready, the coach switches on the next launch, and the
   app tells the person that.
2. Pick the model on every coach request. Switches without a relaunch, one more routing type. Not chosen.
3. Apple's model as a separate service beside the coach. Rejected: SOS, check-in and morning messages would all
   change, which is what the `CoachModel` protocol exists to avoid.

## Design

- **`AppleIntelligenceStatus`**: `ready`, `preparing` (model not ready), `turnedOff` (Apple Intelligence not
  enabled), `unsupported` (device not eligible). Mapped from `SystemLanguageModel.default.availability`, read
  once at launch, injected so tests can set any of the four.
- **`AppleCoachModel: CoachModel`**: a new `LanguageModelSession(instructions: system)` per request (the coach
  is stateless per request today), `streamResponse` with `GenerationOptions(maximumResponseTokens: maxTokens)`.
  Apple streams growing snapshots; the model turns them into the new text only, because `CoachModel.stream`
  yields pieces. Its errors (guardrail, context window, unsupported language) are thrown, so `CoachService`
  falls back to templates as it does for Gemma errors. `load()` prewarms; `unload()` drops the session.
- **Launch (`AppEnvironment.live`)**: `ready` → `AppleCoachModel`; otherwise today's Gemma chain
  (ready-gated, memory-gated MLX). The safety filter, crisis and medical detectors stay in front of either.
- **Onboarding (model step)**: `ready` → the step says the coach is ready with Apple Intelligence, no download;
  `preparing` → "Apple Intelligence is still getting ready. Until then the coach uses short tips; open Unlit
  again once it's done", no download; `turnedOff` → today's download screen plus the hint about turning on
  Apple Intelligence; `unsupported` → today's screen.
- **Settings (model section)**: shows which model the coach uses; same three messages; the Gemma download and
  delete stay available only for `turnedOff` and `unsupported`. An earlier Gemma download on a phone that now
  uses Apple's model can still be deleted there.
- **Strings**: every new string in EN/DE/FR/ES/IT.

## Left to the builder

- Exact wording of the new strings, within the meaning above.
- Whether `AppleCoachModel` prewarms in `load()` or lazily.

## Testing

- Unit tests with an injected status for all four cases: launch picks the right model, onboarding and
  Settings show the right state and offer the download only when they should.
- Snapshot-to-piece conversion tested with a fake snapshot stream.
- A real run needs Apple Intelligence: an iPhone 15 Pro or newer, or the simulator on a Mac with Apple
  Intelligence turned on. The owner's iPhone 14 and 11 Pro must still show exactly today's flow.
