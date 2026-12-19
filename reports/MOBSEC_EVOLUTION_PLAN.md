# MOBSEC evolution — plan and scope (1.1.0)

Branch `feature/mobsec-evolution` (not merged, no release, no tag). Status legend used in every
evolution report: **implemented** (code exists), **laptop-tested** (unit/host tests), **emulator-tested**
(API 34 x86_64 AVD, this build), **historical physical** (user tests of earlier builds on a Redmi
arm64 phone), **not tested**, **blocked**.

| Goal | Delivered | Report |
|---|---|---|
| New domains: mobile, containers, malware triage, OSINT | 8 labs + 4 lessons (58 labs, 24 lessons) | `MOBSEC_CHALLENGE_COVERAGE.md` |
| Learning path with evidence-based mastery | 23 units, 5 stages, mastery from solves/hints/wrong flags, review after 21 days | `MOBSEC_LEARNING_PATH.md` |
| Initial-level placement test | adaptive, 6 domains × 3 tiers, never mastery | `MOBSEC_LEARNING_PATH.md` |
| Coach: lab tutor, safety guard, 18 KB concepts | deterministic Rust before the model; KB 171 → 189 docs; model unchanged | `MOBSEC_AI_EVOLUTION.md` |
| Tests and evidence | Flutter, Rust, 608-q regression, 60-q evaluation, emulator | `MOBSEC_EVOLUTION_TEST_REPORT.md` |
| Readiness | statuses, risks, physical-device status | `MOBSEC_EVOLUTION_READINESS.md` |

Out of scope by rule: retraining or replacing the model (SHA-256 `b48fd529…7b5845` kept), changes to
historical runs (`slm/runs/r4`, earlier r5 files), the 50 existing lab archives, `labs/hero_labs.py`.
