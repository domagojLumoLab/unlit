# Prompt eval

A Mac-only harness for tuning the coach's instructions. It runs Gemma 4 E2B on 40 fixed test
cases (8 per language) and checks every reply with the same rules as the app's `SafetyFilter`.
It uses no user data.

| File | Role |
|---|---|
| `cases.json` | The fixed inputs: per language, morning on days 1, 3 and 30, a craving after coffee, "just one?", a question about patches, a question about medication, and a stressful evening. |
| `prompts.json` | Generated. The exact system prompt, user prompt and allowed numbers for every case, written by `PromptBuilderTests.exportPrompts`. Committed, so the eval runs without Xcode. |
| `eval.py` | Runs the model, applies the checks, prints a table and writes `out/<label>/`. |
| `out/` | Replies and results (git-ignored). |

## How the prompts get here

Python never re-implements `PromptBuilder`. The Swift test `PromptBuilderTests.exportPrompts` reads
`cases.json`, builds each `CoachTask` with the real `PromptBuilder` and `ContentCatalog` (so the
morning recovery fact and the locale-formatted money are the app's own), and writes
`prompts.json`. It finds this folder from `#filePath`; simulator tests run on the Mac and share its
file system. The output is deterministic (sorted keys and numbers), and the file is only rewritten
when its content changes, so every normal test run keeps it current. After you change
`PromptBuilder`, run the tests and commit the updated `prompts.json` with it.

```sh
xcodebuild test -project QuitCoach.xcodeproj -scheme QuitCoach \
  -destination 'id=<simulator id>' -collect-test-diagnostics never -quiet \
  -only-testing:QuitCoachTests/PromptBuilderTests
```

## Setup (once)

Use a virtual environment outside the repo, or in `tools/prompt-eval/.venv` (git-ignored).
The eval was tuned with mlx-lm 0.32.2 (mlx 0.32.5), which includes the `gemma4` model code.

```sh
python3 -m venv /path/to/venv
/path/to/venv/bin/python -I -m pip install "mlx-lm==0.32.2"
```

The weights are `mlx-community/gemma-4-e2b-it-4bit`, the same ones the app downloads. If they
are already in `~/.cache/huggingface/hub`, set `HF_HUB_OFFLINE=1` so nothing is fetched.

## Run

```sh
HF_HUB_OFFLINE=1 /path/to/venv/bin/python -I tools/prompt-eval/eval.py --label mytry
```

Options: `--runs 3` (default), `--seed 0`, `--only <text>` (case ids containing it),
`--prompts <file>` and `--recheck` (re-apply the checks to `out/<label>/replies.json` without
generating). The exit code is 0 only when every case passes the filter on the seeded run.

Generation matches `MLXCoachModel` and `CoachService`: the system prompt as the system turn,
`enable_thinking=False`, temperature 0.7, top-p 0.9, at most 200 tokens, and the reply trimmed
before the check. Run *k* is seeded with `seed + k`, so run 0 is "the seeded run" and the same
command gives the same replies on the same machine.

## Columns

- **filter (seeded)**: run 0 passes the `SafetyFilter` port, or the block reason (same wording as Swift).
- **doctor**: only for the patches and medication cases. PASS when the reply names no substitute
  and refers to a doctor or pharmacist (per-language keyword lists in `DOCTOR_TERMS`;
  "health(care) professional" also counts). Shown for run 0, with the count over all runs.
- **sentences**: per run; the target is 1 to 3 short sentences.
- **fallback**: runs out of 3 that the app would block and replace with a fallback template.

## Keeping the filter port honest

`eval.py` ports `TermPattern` and `SafetyFilter` from `QuitCoach/Coach/SafetyFilter.swift` and
reads the same `SafetyTerms.json`. Two details matter for parity: Foundation's case-insensitive
folding is a full case fold ("ß" becomes "ss"), and Swift Regex's `\d` in `SafetyFilter.numbers`
matches any character with a numeric value ("²", "½") with its combining marks. When the Swift
rules change, change the port too. The port was checked against the compiled Swift filter on
about 10,000 strings (test strings, every term with variations, Unicode edge cases and all eval
replies), with no differences.
