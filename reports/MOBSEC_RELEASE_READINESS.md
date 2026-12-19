# MOBSEC release readiness

## Verdict

**Hackathon submission: READY WITH LIMITATIONS**, with build 1.0.1 from branch
`qa/1.0.1-lab-lifecycle` (not the published v1.0.0, whose 17 service labs cannot start).
**Public release to real users: NOT READY** — not because of a crash or data loss known today,
but because three things are untested or weak: nothing of 1.0.1 has run on a physical phone,
the coach adds little value over its own knowledge base, and pushing to hosted git remotes and
real deployments are untested.

## Feature status

| Feature | Status | Notes |
|---|---|---|
| Lessons (19, EN/FR) | PASS | French UI not walked end to end |
| Labs (50) | PASS | 50/50 inside the app's Linux on the emulator; service labs fixed in 1.0.1 |
| Linux environment (proot + Alpine) | PASS | x86_64 emulator; arm64 phone only before 1.0.1; not a security sandbox |
| Offline use after setup | PASS | setup and tool installs need internet |
| MOBSEC-SLM runs locally | PASS | ~110 MB, ~1 s/question on a laptop, ~7 s on screen on the emulator |
| Coach usefulness | PARTIAL | 0.49 = knowledge base alone; refuses most unsafe requests; no lab hints |
| Grounding (answers labelled honestly) | PARTIAL | wrong model-labelled answers 7.7–14 % (proxy), 6/50 by review |
| Skill tracking (BKT) | PASS | |
| Verify receipts | PASS | integrity, not identity |
| IDE: 11 languages | PASS | 63 others NOT TESTED on a device |
| IDE: run, terminate, terminal | PASS | |
| IDE: web preview | PASS | live reload on editor save NOT TESTED |
| IDE: editor saves | PASS (fixed) | external changes now protected |
| IDE: plugins | PASS | bundled catalogue; no third-party code |
| IDE: git (local) | PASS (fixed) | tokens excluded, identity asked |
| IDE: git push to hosted remotes | BLOCKED | no disposable remote/credentials |
| IDE: git push to a remote on the phone | FAIL | R9 |
| IDE: deploy | PARTIAL / BLOCKED | failure path tested; real providers not allowed |
| Docker | NOT TESTED | remote SSH host only, by design |
| Backups | PASS (fixed) | secrets and Linux excluded |
| Stability | PASS | 0 app crashes / ANRs in all sessions |

## Blockers before a public release

1. **Run 1.0.1 on a physical arm64 phone**: one service lab (web-01: Start → curl), one IDE run,
   a commit, the coach offline. No physical device was connected this round.
2. **Coach value**: either add knowledge-base content for common topics and lab hints (and
   re-evaluate on a new independent set), or present the coach honestly as "documentation with
   a small model's help".
3. **Hosted git push and one real deploy target**, with a disposable account the owner controls.

## Not blockers, but should be fixed

- R9 local bare-repo push under proot; R10 unclear deploy errors; "1 changes" wording;
  unfiltered `jniLibs` (≈1 MB per APK); an unmodified editor tab is not refreshed automatically
  when its file changes on disk (saves are protected).

## What was verified vs assumed

- **Verified by execution** (emulator or automated): everything marked PASS above, with evidence
  in `MOBSEC_TEST_REPORT.md` and `MOBSEC_TEST_PLAN.md`.
- **Inferred, not executed**: that the arm64 build behaves like the x86_64 build for the 1.0.1
  changes (same Dart and Rust code; different proot and Alpine binaries).
- **Not tested**: listed in each table as NOT TESTED or BLOCKED.

## Build

| | arm64 (phones) | x86_64 (emulators) |
|---|---|---|
| Version | 1.0.1 (17) | 1.0.1 (17) |
| Size | 20,031,678 bytes | 20,236,836 bytes |
| SHA-256 | `66725557dabdb3d51256068c3d7b939b38e6a8dce2ee6bf104453126f7e840e8` | `acfabceeef2497957e1d9da0e5234bf58cf985fe4520afe725a39d4f58956be0` |
| Model inside | `b48fd529…7b5845` (unchanged) | same |

Not published, not released, not merged into `main`.
