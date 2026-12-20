# MOBSEC evolution — readiness

**Verdict: ready for review on the feature branch; not released.** Everything new is implemented,
laptop-tested and emulator-tested, with two partial areas and no physical-device test of 1.1.0.

| Item | Status |
|---|---|
| 8 labs, 4 lessons | implemented, laptop-tested, emulator-tested (58/58 in app; 3/8 fully via UI) — PARTIAL on UI |
| Learning path (23 units, mastery, recommendations) | emulator-tested — PASS |
| Placement test | emulator-tested — PASS |
| Coach tutor + guard | emulator-tested in 2 labs, all 8 via FFI on host — PASS |
| 18 KB concepts | helps on new topics (0.00 → 0.83), small cost on old set — PASS with known regression |
| Model | unchanged, hash verified in both APKs — PASS |
| Security review | malware labs inert, flags not in hints, network-free, no secrets in diff — PASS |
| Discovery cases (unguided presentation, 2 mixed investigations, separate rubric, debrief) | emulator-tested — PASS; mix-01 not driven through the UI (see `MOBSEC_CASES.md`) |
| SOC analyst and detection engineer tracks (7 labs, 3 lessons, mdetect, professional simulation) | emulator-tested — PASS; 4 labs only via the in-app harness (`MOBSEC_PRO_TRACKS.md`) |
| Physical device | **NOT TESTED** for 1.1.0. Historical: the user tested earlier 1.0.0-era builds on a Redmi arm64 phone (linux-01, coach hydra install). 1.0.1 was never installed on the phone either. |

## Risks and follow-ups
1. Run 1.1.0 on an arm64 phone (labs install, one new lab, coach hint, placement).
2. Drive the remaining 5 new labs through the UI one by one.
3. Per-question diff of v8 → v9 to see which retrievals the new documents displaced.
4. Fix the pre-existing `mobcode-core` catalogue test path.
5. Placement summary wording when there are no gaps ("—").
6. The 60-question evaluation is a development set written by the same team; an independent set
   would make the numbers stronger.
