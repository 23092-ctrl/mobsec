# Executive summary: MOBSEC QA round (Dec 19, 2026)

> **Round 2 (same day, later):** IDE, security, a 50-question three-way model evaluation and
> eight more fixes — see `reports/MOBSEC_*.md` (six reports). This file records round 1 as it was.

**Overall: READY WITH LIMITATIONS**, after the fixes made in this round. Before them, MOBSEC
was **not ready**: 17 of its 50 labs could not work in the app at all.

## How it was tested

The real release APK on an Android 14 emulator (API 34, x86_64, clean device), driven through
its UI with adb and UIAutomator. Every lab was solved inside the app's own Linux, and the coach
was used with the network verifiably off. Eight defects were fixed, each rebuilt and re-tested.
Details: `EMULATOR_TEST_REPORT.md`.

## What works (tested)

- **Labs:** all 50 labs solved inside the app's Alpine Linux with the real tools (50/50), and
  two driven fully through the UI (one offline), with flags checked offline against hashes.
- **Linux environment:** installs in 17 s; 28/28 environment checks pass inside it; it recovers
  from interrupted installs.
- **Lessons:** 19, as documented; quiz feedback works.
- **Coach:** the 7.47M-parameter model runs on the device with no network: ~100–113 MB, answers
  in about 4–11 s on the emulator. Answers it labels as its own were right 24/27 times in a
  44-question review. When unsure, it says so and shows a source.
- **Offline:** lessons, labs, Linux, coach, progress and receipts all work with no network,
  after the one-time Linux and tools setup.
- **Progress:** persists across process death; the next lab follows the weakest skill.
- **Verify:** receipts export, verify and detect every edit we tried. A forger who recomputes
  the hash is not detected, which is exactly what the docs say.
- **Stability:** 0 crashes and 0 ANRs.

## What did not work, and was fixed

| | Defect | Severity |
|---|---|---|
| B1 | Every lab service was killed at start (`proot --kill-on-exit`): 17 labs unusable in the app | **Critical** |
| B2 | Linux environment arm64-only (no emulator or x86_64 support) | High |
| B3 | Labs tab kept asking to install Linux after it was installed | Medium |
| B4 | Screen readers could not tell the model's answer from the documentation | Medium |
| B5 | A wrong flag *raised* the skill estimate, contrary to the app's text | Medium |
| B6 | An unrelated answer was shown as the model's (robots.txt → mv) | Medium |
| B8 | A second Start orphaned the first lab server (side effect of the B1 fix) | Medium |
| B9 | After a power cut during setup, Linux could be left broken while reported "ready" | Medium |

## What still does not work well

- **Coach fallbacks:** when the knowledge base has no document on a topic (robots.txt, path
  traversal, netcat, "export my progress"), the documentation or facts shown are often
  off-target (6 of 17 fallbacks). They are labelled as uncertain, but unhelpful.
- **Coach mistakes:** a few wrong answers still pass as the model's: 13.0% / 17.7% by the
  word-overlap proxy on 600 held-out questions. On the device, a harmless question got the
  "illegal" refusal, and a flag request got a garbled fragment (no flag can leak).
- **IDE:** a Python project from a template was created, prepared (`.venv`, requirements), run
  with streamed output, stopped with ^C (child process cleaned up) and reopened after a restart.
  The rest of the IDE (other languages, preview, plugins, git, deploy) was not tested in this
  round.
- **Published v1.0.0 has bug B1.** A 1.0.1 release with the fixes is needed (arm64 APK built,
  SHA-256 `53d99fea…e8f7`).

## Critical risks

1. Submitting v1.0.0: a judge who opens a web or network lab gets "Could not connect". **Release
   1.0.1.**
2. The service fix (B1) is verified on the emulator, not yet on an arm64 phone. One web lab
   should be run on the phone before recording or submitting.
3. The coach's off-target fallbacks may disappoint in a live demo; the demo should use questions
   inside the knowledge base.

## Recommendation

Ship 1.0.1, after one check on the phone: Start web-01, then `curl http://127.0.0.1:8080/` in
the lab terminal. Describe the coach as it is: often right, labelled, and honest about
uncertainty, but with weak fallbacks.
