# Gate result — Gemma 4 E2B on iPhone 14

Model Lab („20× test“), DEBUG build, real iPhone 14 (6 GB). See spec §6.

- Date:
- iOS version:
- Model: `mlx-community/gemma-4-e2b-it-4bit`
- `increased-memory-limit` entitlement active: yes / no

| Criterion | Target | Result | Pass? |
|---|---|---|---|
| App terminations during 20 consecutive generations | 0 | | |
| First token (SOS) | ≤ 3 s | | |
| Generation speed | ≥ 5 tok/s | | |
| Model load | ≤ 10 s | | |

Peak memory (MB):

Sample reply (EN craving prompt):

Decision (if failed, follow spec §6: text-only model → entitlement → Qwen3.5 2B → v1 without AI):
