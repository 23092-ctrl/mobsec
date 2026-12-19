# Discovery challenges: unguided cases, mixed investigations, hidden classification

Branch `feature/mobsec-evolution`, build 1.1.0+19. Status labels as in the other evolution reports.

## Presentation modes
| Mode | What the learner sees before solving | Labs |
|---|---|---|
| Guided / semi-guided | objective, concepts (skill chips), tools, steps, progressive hints | 43 |
| **Unguided case** | a neutral code (`case-xxxx`), a scenario title and brief (artifacts, constraints, objective), mode, level, time. No category, skill, domain, tool, steps or technique. Hints only on request; the first one is general | 15 |
| **Mixed investigation** (also a case) | the same, plus checkpoints phrased as scenario questions ("Which account did the intruder get into?") | 2 new: `mix-01` (5 domains), `mix-02` (4 domains) |

**Where the classification used to leak, and what changed** (`labs/cases.py`, `app/lib/mobsec/labs.dart`, `ui.dart`, `path_ui.dart`, `coach_service.dart`, `app_functions.dart`):
- install path `/root/labs/web-09` → `/root/cases/case-5aad`. Start scripts are rewritten to it at install, and the old folders are removed on upgrade;
- titles and objectives ("Forge the token", "…lowest bit of each colour byte") → scenario briefs;
- skill and tool chips are hidden until solved;
- first hints that named the domain (4 labs) now start with a general hint;
- lesson "Practise" buttons and coach lesson links never open an unsolved case;
- the path screen counts a unit's cases without naming them;
- Home and the coach's "what next" give a neutral reason (no unit name);
- the coach's lab facts give the code, not the id or skill;
- the tutor gives no method before the solve;
- list order is by level, then neutral code, so a family's cases are not side by side.

**Kept internally** (catalogue fields): skills, `case.domains` (several for mixed cases), unit membership, level. These drive skill tracking, the learning path, recommendations, coverage and evaluation.

## After the solve
1. **Five questions before any reveal:** problem, approach, tool, why it works, and the order of the steps. Wrong options come only from cases sharing no domain. They are answered once; skipping records them as wrong.
2. **Debrief:**
   - the real title and domains, concepts, techniques and why they fit, the method, alternatives, and the full solution;
   - **what you demonstrated:** each criterion ✓/✗;
   - **to practise:** the case's own unit first, then units of its domains.

## Evaluation criteria (`app/lib/mobsec/assessment.dart`)
| Guided labs | Unguided cases |
|---|---|
| correct result; no hints; no guessing (< 3 wrong flags) | problem identified (question right **and** no hint used), approach, tool, reasoning (why), connected evidence (mixed: every checkpoint, ≤ 1 wrong answer each), correct result, explanation (step order), no guessing |

- An unguided solve counts as **independent** only with: result, identification, reasoning, explanation, no guessing, connected stages (mixed), and approach **or** tool.
- Otherwise it counts as **assisted**: a correct flag alone never gives mastery.
- Guided criteria are unchanged.
- Limits:
  - multiple-choice answers are a proxy for reasoning and explanation, not a free-text assessment;
  - a learner can still guess a question (1 in 4 per question; all of identification, reasoning and explanation must be right).

## Tested
| Check | Result | Status |
|---|---|---|
| `app/test/mobsec_cases_test.dart` (13 tests): codes, briefs, questions, automated leak check, distractor domains, checkpoints, rubric (flag alone, hints, wrong answers, guessing, skip, mixed), path reasons, display order | 13/13 | PASS (laptop) |
| Full Flutter suite | 183 passed, 5 skipped | PASS (laptop) |
| Rust (slm-runtime, mobsec-ffi) | 36 passed | PASS (laptop) |
| Host solver | 60/60 | PASS |
| Inside the app on the emulator (cases solved in `/root/cases/<code>`, 3 case services started there) | 60/60 (`inapp_labs_60.txt`) | PASS (emulator) |
| Upgrade: 15 old category-named folders removed at launch; "Install all labs (17)" → "All 60 labs are installed" | yes | PASS (emulator) |
| Labs list: cases show only code, scenario title, mode, level, time | yes (`case_list.png`) | PASS (emulator) |
| `mix-02` in full through the UI | investigated in the terminal; one wrong then three right checkpoints; flag; 5 right answers → debrief, all ✓, "independent solve" | PASS (emulator) |
| `case-fe16` (mob-02) | general first hint, flag, problem misidentified → "assisted"; real title revealed only then | PASS (emulator) |
| `case-2cc3` (crypto-05), offline | flag, questions skipped → "assisted", all answers stored as wrong | PASS (emulator, Wi-Fi and data off) |
| Coach in `case-bcd4` | general hint 1, hint 2; "show me the solution" → next hint, no method; flag refused | PASS (emulator) |
| Path unit sheet, Home recommendation | "2 unguided case(s) also count here"; "An unguided case at your level…" | PASS (emulator) |
| Persistence after reinstall and cold start | solves, answers, checkpoints kept | PASS after a fix (below) |
| `mix-01` through the UI | solved in-app by the harness, checkpoints not entered through the UI | NOT TESTED in UI |
| Phone | — | NOT TESTED |

Bugs found and fixed on the emulator:
- `Progress.load()` didn't notify listeners, so after a cold start the Labs list could be built before progress was read and show solved cases concealed. This race already existed for the solved-flag icons.
- The debrief's practice list cut off the case's own unit.

## Residual leaks, by design or out of reach
- **Artifacts name their setting:** `ftp.pcap`, `docker-compose.yml`, `iocs.txt`, a phone folder. That is realistic evidence; the discipline and technique stay hidden. The 11 older archives are frozen, so their file names are unchanged.
- **The word-list leak test catches keywords, not meaning.** 7 of the 17 internal titles/objectives trip it; all 17 briefs were also reviewed by hand.
- **"N unguided cases also count here"** shows that a unit has cases, not which ones.
- **The catalogue inside the APK** (`labs.json`) holds the classification. A learner who unpacks the app can read it, as they could read the hashed flags' metadata.
- **Progress on upgrade:** older unguided solves have no answers yet, so they count as assisted until the learner answers the questions from the lab page ("Answer 5 questions to unlock the debrief"). Files a learner left in an old `/root/labs/<case id>` folder are removed with it.
