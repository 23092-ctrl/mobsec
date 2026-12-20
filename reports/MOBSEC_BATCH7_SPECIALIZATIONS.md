# Batch 7: red team operations, vulnerability research, binary exploitation, threat intelligence

Hand-written companion to the generated `MOBSEC_SPECIALIZATION_LEARNING_PATHS.md` and
`MOBSEC_CURRICULUM_IMPLEMENTATION_STATUS.md`. Builder: `labs/spec_labs8.py`. Version 1.1.0+28.

## 1. Initial audit (repository at 737f4aa / 782ee4c, version 1.1.0+27)

The stated baseline matched the repository: 19/23 complete, 99/115 stages, 103 lessons, 130 labs,
29 missing components.

| Specialization | Existing | Missing |
|---|---|---|
| Red team operations | beginner: l3-redteam, l0-safety; rt-01 (guided L5) | developing to professional: lesson and practice (8) |
| Vulnerability research | beginner: l3-vulnresearch; vr-01 (guided L5) | developing to professional: lesson and practice (8) |
| Binary exploitation | beginner: l3-memory-safety; bx-01 (guided L5) | developing to professional: lesson and practice (8) |
| Threat intelligence | beginner: l1-hashes, l4-malware-triage; crypto-02 (guided L1). Practice without a lesson: soc-02 (intermediate, guided L3), mal-02 (advanced, unguided L6), mix-01 (professional, unguided L7) | developing lesson and practice; intermediate, advanced and professional lessons (5) |

Constraints the audit revealed:
- **Starting levels:** red team, vulnerability research and binary exploitation start at level 5,
  so every later stage must be level 5 or higher.
- **Threat intel's developing lab:** it must stay at level 3 or below, because the preserved
  intermediate lab is level 3.

## 2–4. What was added

| Specialization | Stage | Lesson | Practice | Mode, level |
|---|---|---|---|---|
| Red team | Beginner | l3-redteam, l0-safety | rt-01 | guided L5 |
| | Developing | **l4-rt-recon** | **rt-02** "What can they see from outside?" | semi-guided L5 |
| | Intermediate | **l5-rt-attack-paths** | **rt-03** "The way to the finance database" | semi-guided L6 |
| | Advanced | **l5-rt-detection-gaps** | **rt-04** "What did they miss?" | unguided L7 (case) |
| | Professional | **l5-rt-engagement-report** | **rt-05** "Writing it up for Northwind" | unguided L7, simulation |
| Vulnerability research | Beginner | l3-vulnresearch | vr-01 | guided L5 |
| | Developing | **l4-vr-boundaries** | **vr-02** "Where does each field end?" | semi-guided L5 |
| | Intermediate | **l5-vr-root-cause** | **vr-03** "The input the fuzzer lost" | semi-guided L6 |
| | Advanced | **l5-vr-fix-review** | **vr-04** "Closed, they said" | unguided L7 (case) |
| | Professional | **l5-vr-advisory** | **vr-05** "Report B" | unguided L7, simulation |
| Binary exploitation | Beginner | l3-memory-safety | bx-01 | guided L5 |
| | Developing | **l4-bx-stack-frames** | **bx-02** "Draw the frame" | semi-guided L5 |
| | Intermediate | **l5-bx-integer-bounds** | **bx-03** "The check that looks right" | semi-guided L6 |
| | Advanced | **l5-bx-mitigations** | **bx-04** "Four builds, one bug" | unguided L7 (case) |
| | Professional | **l5-bx-exploitability** | **bx-05** "Readers that crash" | unguided L7, simulation |
| Threat intelligence | Beginner | l1-hashes, l4-malware-triage | crypto-02 | guided L1 |
| | Developing | **l3-ti-foundations** | **ti-01** "Three feeds, one block list" | semi-guided L3 |
| | Intermediate | **l4-ti-correlation** | soc-02 (preserved) | guided L3 |
| | Advanced | **l5-ti-campaigns** | mal-02 (preserved) | unguided L6 (case) |
| | Professional | **l5-ti-reporting** | mix-01 (preserved) | unguided L7 (case) |

**Totals:** 16 lessons and 13 labs, covering the 29 missing components.

## 5. Educational objectives (what each lab assesses)

**Red team**
- **rt-02 (recon within scope):** reveal a host that only certificate logs show, and apply a scope
  rule on both name and address (one host qualifies by name but not by address).
- **rt-03 (attack paths):** run a shortest-path search over relationships, discarding the edges that
  deployed controls break. The path that looks shortest on paper is unusable.
- **rt-04 (exercise review):** separate a visibility gap (no sensor), a detection gap (records but
  no alert) and an alert wrongly credited to the exercise (approved administration).
- **rt-05 (professional simulation):**
  - **Checkpoints:** a rules-of-engagement deviation, an unsupported finding, the entry point.
  - **Deliverables:** an engagement report, and a remediation plan scored for required and harmful actions.

**Vulnerability research**
- **vr-02 (boundaries):** a field whose limit exceeds its space. The learner reproduces with bounded
  inputs and finds the smallest length that silently corrupts the neighbouring field.
- **vr-03 (root cause):** a real AddressSanitizer report mapped to the code path, from which the
  learner derives the triggering input condition and the input the fuzzer lost.
- **vr-04 (fix review):** a two-component service where the fix blocks the reported input but not
  the 16-bit truncation. The learner computes which inputs are still reachable and reproduces on v2.
- **vr-05 (professional simulation):**
  - **Evidence:** two real sanitizer reports across two versions.
  - **Task:** find the function the patch left open, fix a faithful Python model, and verify it on
    crash inputs and regression vectors.
  - **Deliverable:** an advisory.

**Binary exploitation**
- **bx-02 (stack frames):** rebuild a real x86-64 frame (arguments, locals, saved rbp, return
  address) from the listing.
- **bx-03 (size bugs):** a signed length check bypassed by negative values, and an off-by-one that
  silently clears a security flag. A Python model reports the effect without touching memory.
- **bx-04 (mitigations):** canary, NX and PIE read from four real builds, matched with
  crash and address records. The learner identifies the build whose fixed addresses and missing
  overwrite check suit code reuse.
- **bx-05 (professional simulation):** a hardened build whose heap overflow reaches a function
  pointer the stack protector cannot see.
  - **Checkpoints:** vulnerable function, first field overwritten, whether the canary helps.
  - **Deliverables:** a security report and a remediation plan scored for required and harmful actions.

**Threat intelligence**
- **ti-01 (feeds):** normalise three feeds (defanged, mixed case, trailing dots, URLs) and apply a
  written policy covering reliability, score, age, sinkholing, allowlist and corroboration. The flag
  is a hash of the resulting list, so no answer is stored in the lab.
- **New lessons for the preserved labs:** each teaches what its lab needs.
  - **l4-ti-correlation** (soc-02): validating a match in context and correlating alerts.
  - **l5-ti-campaigns** (mal-02): exact fingerprints versus names, pivots, time, and the limits of
    attribution.
  - **l5-ti-reporting** (mix-01): separating facts, judgements and hypotheses, plus confidence
    levels and indicators with context and handling labels.

**Binary exploitation's own progression.** Its five stages use their own labs; none is shared with
reverse engineering, and a test enforces this.

**Analysis only.** No payload, shellcode or control-flow hijack chain is built anywhere. Code reuse
is discussed as a consequence of fixed addresses, not constructed.

## 6. Real, synthetic or simulated evidence

Every new lab's debrief now ends with an evidence note in English and French.

| Lab | Evidence |
|---|---|
| rt-02–rt-05 | synthetic records written for training; nothing scanned or attacked |
| vr-02, vr-04 | harmless Python programs that really run in the app |
| vr-03, vr-05 | harmless C programs; their sanitizer reports are real output from running them on the build machine, normalised (process ids, addresses, paths and build ids removed). vr-05 also has a faithful Python model that runs in the app |
| bx-02, bx-03 | real x86-64 builds and listings, inspected statically; bx-03 adds a Python model |
| bx-04 | four real builds (inspected with readelf in the app); crash and address records are illustrative, generated for training |
| bx-05 | real build, listing and sanitizer report (normalised); field notes are fictional |
| ti-01 | fictional feeds, sources and ratings |

x86-64 binaries are never run on the arm64 phone; lessons and READMEs say so.

## 7. Execution environment and offline use

- **Tools:** everything runs in the app's Alpine with python3, jq, BusyBox utilities and readelf.
  readelf comes from the binutils toolbox entry (`strings`), which is also how the
  reverse-engineering labs declare it. The Alpine minirootfs and these packages are downloaded the
  first time; after that, every lab works offline.
- **Offline run:** all 13 new labs solved in the app's Linux with airplane mode on and ping failing:
  13/13.

## 8. Tests

**Laptop**

| Check | Result |
|---|---|
| Flutter suite | 210 passed, 5 skipped |
| Host solver | 143/143 |
| Duplicate flags / lesson leaks / case leak test | 0 / none / pass (49 cases, EN and FR) |
| Lock tests (`labs/test_case_lock.py`) | 3 pass |
| mdetect unit tests | pass |
| Archives rebuilt twice | byte-identical |
| Negative checks | unfixed model, harmful plan and incomplete plan all rejected |

**Emulator (x86-64, 1.1.0+28)**

| Check | Result | How |
|---|---|---|
| New labs in the app's Linux | 13/13 | automated (`inapp_batch7.txt`) |
| Same, airplane mode | 13/13 | automated (`inapp_batch7_offline.csv`) |
| Lesson commands and guided steps | pass | automated script in the app's Alpine |
| bx lesson → bx-02 flag; ti lesson → ti-01 flag | accepted | by hand in the UI |
| bx-05 case | no category; 3 checkpoints (one wrong try recorded); remediation checker run in the app (a harmful plan gives "not yet"); flag accepted; reflection; then the debrief | by hand in the UI |
| Crash buffer | empty | adb logcat |

Not verified by hand in the UI: the flag forms of rt-02–rt-05, vr-02–vr-05, bx-03 and bx-04. Their
flags were checked by the in-app script against the catalogue hashes. Nothing was run on the
physical phone.

Reviewing screenshots found one leak the automated check missed: a lesson example computed bx-02's
answer. I replaced every lesson example that mirrored lab specifics: bx-02's offsets, bx-03's
off-by-one, vr-02's field size, vr-03's region size and bx-05's crash bytes.

## 9. Security verification

- **Model and protected files:** model SHA-256 unchanged (`b48fd529…d7b5845`); `slm/`,
  `labs/hero_labs.py` and the model untouched; QA branch untouched.
- **Sensitive-data scan:** clean, over the diff and inside the new archives.
- **Compiled binaries:** checked for local paths; none found.

## 10. Changes to existing content

- **Labs:** none of the 130 existing labs changed, in `labs.json` or in their archives. The app
  offered exactly the 13 new labs to install.
- **Units:** three existing units gained one lesson each, so the new threat-intel lessons belong
  to the units holding their labs:
  - `soc-monitoring` + l4-ti-correlation;
  - `malware` + l5-ti-campaigns;
  - `investigations` + l5-ti-reporting.
- **`labs/cases.py`:** distractors are drawn from other cases, so a new case could reshuffle the
  wrong options of existing ones. Batch 6 saw this with 22 cases. Each case's reflection questions
  are now generated once and kept in `labs/case_assess_lock.json`. They regenerate only when the
  case's own correct answers change, and the regeneration is reported. Tests cover adding a case
  (no existing case changes) and changing one case (only that case regenerates).

## 11. Remaining gaps

None in the 23 × 5 matrix:
- **Specializations:** 23/23 complete, 0 partial, 0 planned.
- **Stages:** 115/115 complete; 0 missing lessons or labs.
- **Content:** 119 lessons, 143 labs, 86 units (recounted from the repository).

Seven professional stages from earlier batches keep a note on what needs an environment beyond the
phone (live clusters, real cloud accounts, isolated Windows labs). These describe limits, not
missing components.
