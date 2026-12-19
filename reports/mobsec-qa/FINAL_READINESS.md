# Final readiness

## Status: **READY WITH LIMITATIONS** (for version 1.0.1, the code as of this report)

Version 1.0.0, as tagged and published before this round: **NOT READY**. Its web, network and
programming labs (17 of 50) cannot start their services in the app (B1).

## Does MOBSEC deliver what it promises?

| Promise | Verdict |
|---|---|
| Learn: 19 bilingual lessons | **Yes.** 19 confirmed and working; French present, though the French UI was not walked through |
| Labs: 50 real labs, levels 0–7, offline flag checks | **Yes, after B1.** 50/50 solved inside the app's Linux; UI flow verified on two labs |
| A real Linux on the phone | **Yes.** Alpine through proot: install, terminal, tools, recovery; not a security sandbox, as the docs say |
| MOBSEC-SLM on the device | **Yes.** Local, offline, stable, ~110 MB, seconds per answer |
| The coach says when it doesn't know | **Partly.** It often does, and labels every answer's source (accessible after B4). But some wrong answers still pass as the model's (13–18% by proxy; 2 of 27 in the on-device review), and fallbacks are often off-target |
| Offline | **Yes, after setup.** Linux and tools need the internet once; everything else ran disconnected |
| Skill tracking (BKT) that drives recommendations | **Yes, after B5.** Estimates now move as the app says; recommendations follow the weakest skill |
| Verify: a receipt anyone can check | **Yes, within its stated limits.** Integrity, not identity |

## Evidence

- Emulator runs: `EMULATOR_TEST_REPORT.md`, `evidence/`, screenshots.
- Labs: `LABORATORY_RESULTS.csv` (50 rows), harness `tools/qa/inapp_labs.py`.
- Model: `MODEL_EVALUATION.md`, raw answers in `model/answers.jsonl`; harness
  `tools/qa/coach_eval.py`.
- Offline: `OFFLINE_TEST_REPORT.md`.
- Bugs: `BUGS_AND_FIXES.md`.
- Tests on the final code:
  - Flutter: 124 passed, 5 skipped (pre-existing MobCode tests needing absent tools);
  - Rust: 26 passed, plus 15/15 grounding tests with the real model;
  - `labs/verify_labs.py`: 50/50;
  - analyzer: 4 pre-existing info notes.

## Not tested (remain NOT TESTED)

- The B1 fix on an arm64 phone. The same code runs there, but it was not executed.
- TalkBack itself (only the accessibility tree).
- The French UI end to end.
- The coach's install-on-"Yes" in this round (tested on the phone before).
- The IDE beyond one Python project: other languages, web preview, plugins, git, deployment.
- Other Android versions and real-device battery and thermal behaviour.
- Network traffic capture. Offline was proven by disconnection, not by a packet log.

## Conditions for READY

1. Publish 1.0.1 (the fixes), not 1.0.0.
2. On the phone: start one web lab and reach it from its terminal.
3. Improve or narrow the coach's fallbacks (new KB documents for common topics, or "not in the
   knowledge base" when the nearest document doesn't match the question).
