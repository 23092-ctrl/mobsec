# Professional tracks: SOC analyst and detection engineer

Branch `feature/mobsec-evolution`, build 1.1.0+20. These are the first two complete professional tracks. The full map of all 23 specializations, with environments and the planned order, is in `MOBSEC_PRO_CURRICULUM_MAP.md`; the engine is described in `MOBSEC_DETECTION_ENGINE.md`.

## What a learner gets
| Unit (stage) | Lesson | Labs | Format |
|---|---|---|---|
| Security monitoring and alert triage (intermediate) | `l3-soc`: what a SOC does; SOC ≠ red team; true, false and benign positives | `soc-02` Morning alert queue | guided |
| Investigation and incident classification (advanced) | `l4-soc-investigation`: correlate, timeline, classify, contain before you eradicate, report | `soc-03` timeline across mail/EDR/proxy · `soc-04` ticket #4471 | semi-guided · **unguided case** |
| Detection engineering (advanced) | `l4-detection`: precision and recall, thresholds, over-fitting, held-out evaluation | `det-01` first rule · `det-02` tune a noisy rule · `det-03` hunt with no alert | guided · semi-guided · **unguided case** |
| Professional simulation: night shift (expert) | — | `sim-01`: an unknown overnight event; VPN, SSH, EDR and proxy evidence; 3 checkpoints; incident report; detection rule | **professional simulation** (unguided, mixed) |

- **Tracks** (`curriculum.json` → `tracks`):
  - SOC analyst = logs → monitoring → investigation → simulation;
  - Detection engineer = logs → monitoring → detection → simulation;
  - both enter through `linux-basics` and `logs-analysis`.
- **Deliverables:**
  - triage verdicts with reasons;
  - a timeline;
  - `incident_report.md` (its form is checked by `report_check.py`; whether its conclusions are right is checked by the checkpoints and questions);
  - rules scored on held-out data.
- **Data:** everything is synthetic: fictional people and hosts, reserved addresses and `*.example.invalid`. Nothing executes; the "attacker" exists only as log lines. Each lab page says "Synthetic data … Not a live system".

## Learning engine
- **Entry:**
  - a track opens when each entry unit has a solved lab or was assessed by the placement test;
  - lessons alone never open it (tested);
  - before that, a track lab shows "Recommended first: …" but stays open to someone who already knows the material;
  - unsolved cases get no banner, because it would name their category.
- **Mastery:**
  - hints or guessing make a solve assisted;
  - unguided cases need the post-solve questions;
  - the simulation also needs connected checkpoints (at most one wrong answer per checkpoint).
- **Remediation:** 3 wrong flags on a track lab → its lesson, with the reason (tested).
- **Competencies:** new skills `soc` and `detection`; labs carry several skills (logs, soc, detection, networking).

## Tested
| Check | Result | Status |
|---|---|---|
| Engine tests (18), laptop and inside the app's Alpine | 18/18 both | PASS |
| Reference rules agree with generator ground truth (dev and test, 3 labs) | asserted at build | PASS |
| Deterministic archives (built twice, same SHA-256) | yes | PASS |
| Host solver | 67/67 | PASS |
| In the app on the emulator, the 7 new labs | 7/7 (`inapp_soc_track.txt`) | PASS (emulator) |
| Flutter tests (+9 track tests, case tests updated) | 191 passed, 5 skipped | PASS (laptop) |
| Path screen: two tracks, status, units, deliverables, environment | yes | PASS (emulator) |
| det-01 through the UI | starter rule 500 false positives → syntax error shown for a bad clause → threshold rule 20/0/0 → coach hints 1, 2 (EN, FR) → wrong code rejected → right code → assisted (2 hints) → Reset restores the starter rule | PASS (emulator) |
| sim-01 through the UI, **offline** | evidence in the terminal → 3 checkpoints (2 wrong answers came from my input script, still within limits) → report form 13/13 → rule 6/0/0 → code accepted → 5 right answers → debrief: independent | PASS (emulator) |
| soc-04 (case) through the UI | general first hint → flag → approach answered wrong → assisted; debrief puts its unit first | PASS (emulator) |
| Persistence after force-stop; no stray processes | solves, hints, answers kept; no python3 or proot left | PASS (emulator) |
| soc-02, soc-03, det-02, det-03 page by page in the UI | solved in the app by the harness only | NOT TESTED in UI |
| Phone | — | NOT TESTED |

- **How the report was entered:** the filled `incident_report.md` was pushed with adb, standing in for typing it in the editor, because `adb input` can't type a long document. The checker then ran on the device.
- **Bugs found and fixed:**
  - Tuesday times showed as `25:02` (the clock formatter didn't wrap at midnight);
  - `…` was escaped as `…` in JSON;
  - labs offered to install BusyBox tools (grep, sort) that were already present;
  - the track sheet ignored placement.

## Environment limitations
- Synthetic telemetry stands in for a SIEM: no live data sources, no real-time stream, no query language beyond `where` and `count by`.
- A single-file incident report can only be checked for form offline; content is assessed through checkpoints and multiple-choice questions, which are proxies.
- Unit and case titles still show that a simulation belongs to the SOC track; the incident's category stays hidden until it is solved.
- None of this is equivalent to working in a production SOC; it trains the reasoning and the artefacts.

## Next priorities
In order:
1. Web and API penetration testing, with intentionally vulnerable local services only, fixes verified by retest, and the "web attack → logs → detection" purple scenario reusing mdetect.
2. Mobile application testing (emulator-based dynamic part).
3. Network and infrastructure (synthetic captures; isolated lab for multi-host work).
4. Cloud (simulated configurations and audit logs).
5. Malware analysis and advanced DFIR.
6. Red, blue and purple simulations.

Each follows the same method: map the specialization first, then build complete units and verify them.
