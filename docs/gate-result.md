# Gate result — Gemma 4 E2B on iPhone 14

Model Lab („20× test“), DEBUG build, real iPhone 14 (6 GB). See spec §6.

- Date: 2026-12-03
- iOS version: not recorded
- Model: `mlx-community/gemma-4-e2b-it-4bit` (text-only load)
- `increased-memory-limit` entitlement active: in project; no termination observed

| Criterion | Target | Result | Pass? |
|---|---|---|---|
| App terminations during 20 consecutive generations | 0 | 0 (20/20 completed) | ✅ |
| First token (SOS) | ≤ 3 s | run 1 (cold): 8.89 s; runs 2–20: 0.61–0.77 s | ✅ with warm-up (see decision) |
| Generation speed | ≥ 5 tok/s | 15.6–18.9 tok/s | ✅ |
| Model load | ≤ 10 s | 4.5 s (model already on disk; first measurement of 790.7 s included the ~2 GB download) | ✅ |

Peak memory (MB): 3509 on run 1, then a steady 2766–2805.

Sample reply (EN craving prompt, "I really want a cigarette right now. Work was stressful and everyone on the break is smoking."):
> It sounds like you're feeling a strong urge right now. Take a deep breath and just focus on finding a calm space for yourself.

Decision: **PASS — Gemma 4 E2B stays the v1 model.** The first generation after load is slow because of GPU warm-up. To fix it, the app loads the model in the background at launch and runs one short warm-up generation, so the first SOS reply is already warm (Task 6 CoachService / Task 12 SOS). Peak memory on the first run (~3.5 GB) is the tightest point. Keep watching it in the Task 16 device check (10 min of SOS chat).
