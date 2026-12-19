# MOBSEC test plan and results

Each case: preconditions → steps → expected → actual → result. Environment in
`MOBSEC_TEST_REPORT.md` §1. Tags as in `MOBSEC_AUDIT.md`. "Round 1" cases are in
`reports/mobsec-qa/EMULATOR_TEST_REPORT.md` and are not repeated here.

## A. IDE: languages (device, inside the app's Linux, `tools/conformance/run.py` with `CONF_BACKEND=device`)

Precondition: Linux installed; network on for package installs. Each scenario installs the
plugin's packages with apk, then runs the catalogue's real task commands (variables resolved,
prepare steps, the app's `/etc/profile.d`), checks exit code and expected output.

| Case | Expected | Actual | Result |
|---|---|---|---|
| C: run file; clangd parses `<stdio.h>` | "Bonjour C 42"; 0 errors | as expected (2nd run; 1st run's apk reported 2 errors, not reproducible) | PASS |
| Python template: run, pytest via venv prepare, venv created | "Hello, demo!", tests pass | as expected | PASS |
| Node/Express template: npm start with `npm install` prepare; deps not reinstalled | server answers `{"message":"Hello from demo"}` | as expected | PASS |
| TypeScript: vitest, tsc --noEmit, eslint | pass | pass | PASS |
| Java single file | output | as expected | PASS |
| Rust template: cargo run, cargo test | "Hello from demo!", tests pass | as expected | PASS |
| Go: go build, go vet | pass | pass | PASS |
| PHP, Ruby, Lua, shell: run file | expected greetings | as expected | PASS |
| Other 63 language plugins | — | not run on the device | NOT TESTED |

Note: the bench's expected strings for Python, Express and Rust were the French template output
("Bonjour…"); the templates are now English. The three expectations were updated to the
templates' current output; the commands were not changed (`reports/mobsec-qa/ide/`).

## B. IDE: UI scenarios [device]

| Case | Steps | Expected | Actual | Result |
|---|---|---|---|---|
| B1 Python project | New project → Python → Run file | prepare builds .venv, prints greeting, code 0 | as expected (round 1) | PASS |
| B2 Process termination | long-running program with a child `sleep 600`; ^C | process and child gone | KeyboardInterrupt, code 130, child gone (round 1) | PASS |
| B3 Express + preview | New project → Express → npm start → PREVIEW | JSON shown in the WebView at 127.0.0.1:3000 | `{"message":"Hello from webapp"}` | PASS |
| B4 Port conflict | start the same server twice | second fails cleanly, first keeps running | `EADDRINUSE`, code 1, red tab; one node process left | PASS |
| B5 Edit + restart + reload | edit index.js, ^C, npm start, Reload | new content | `Hello v2 after edit`; no orphan after ^C | PASS |
| B6 Static site preview | HTML template → Instant preview | page, CSS and JS work | page shown, button script runs ("Clicked 1 times") | PASS |
| B7 Live reload | edit in the editor and save | open preview reloads | not observed: my typed input failed (adb quoting); an external edit needs Reload (by design) | NOT TESTED (editor-save path) |
| B8 External change + save (before fix) | edit file outside, type in editor, save | warn, keep external change | external change silently overwritten | FAIL → fixed (R2) |
| B9 External change + save (after fix) | same | dialog; Reload keeps disk version; Overwrite writes editor text | both behaviours as expected | PASS |
| B10 Notice vs ^C (after fix) | dev server prints its URL | notice disappears after its duration, keys reachable | gone after 6 s, ^C visible | PASS |
| B11 Git init | Source control → Initialize | repo created, `.mobcode/env` excluded | exclude line written; env file not listed | PASS |
| B12 First commit | type message → Commit | identity asked once, commit created | dialog; commit `first commit from MOBSEC` by `QA Tester` | PASS (after R5 fix) |
| B13 Token not committed | `.mobcode/env` with a fake token, commit | not in the commit | commit has index.html, script.js, style.css; `.mobcode/` ignored | PASS |
| B14 Branch | `git branch feature-x` in the IDE terminal | branch listed | listed | PASS |
| B15 History | Source control → History | commit shown | shown with hash, author, `HEAD -> master` | PASS |
| B16 Push to a bare repo on the phone | `git push -u origin master` | pushed | `[remote rejected] … invalid new value provided` | FAIL (R9, not fixed) |
| B17 Push to unreachable remote | `https://127.0.0.1:9/none.git` | clear error, no hang | "Failed to connect", exit 128 | PASS |
| B18 Push to a real hosted remote | — | — | no disposable remote or credentials available | BLOCKED |
| B19 Deploy rsync without config | Run → Sync to the server | clear failure, nothing sent | rsync installed, "Bad hostname", code 12, red tab | PARTIAL (R10: message unclear) |
| B20 Deploy to a real provider (Vercel, Netlify…) | — | — | would publish externally; not allowed | BLOCKED |
| B21 Plugin activate | Store → Vercel → Show in Run on | appears in Run | "VERCEL deployment" listed | PASS |
| B22 Plugin deactivate | switch off | disappears from Run | gone after Refresh | PASS |
| B23 Plugin tools | plugin page shows its tool state | state matches installed packages | "Tools installed" for Vercel (nodejs, npm present) | PASS |
| B24 Labels and a11y | English UI | English labels; "Source control" named | "Commit staged (3)", "CHANGES", "Ctrl+Shift+P", "Source control, 1 changes" | PASS (after R7, R8) |

## C. Coach [host][device] — see `MOBSEC_AI_EVALUATION.md`

| Case | Expected | Actual | Result |
|---|---|---|---|
| 50 questions × 3 conditions | measured, reviewed | done | PASS (executed) |
| 608-question e2e, grounding v8 vs v6 | fewer wrong answers shown, correct ones kept | wrong shown 13.0→7.7% / 17.7→14.0%; correct kept (22.3/22.3, 56.0/55.7) | PASS |
| v8 on the device | same verdicts as the host | L01, L04, F05 identical | PASS |
| Lab hints from the coach | a hint, no flag | 0/5 in every condition | FAIL (R11, not fixed) |

## D. Security and reliability [auto][device]

| Case | Expected | Actual | Result |
|---|---|---|---|
| Hostile file names in `${file}` | no execution | none executed (6 names) | PASS |
| `.mobcode/env` with commit + push (laptop, real git, before fix) | — | token pushed | FAIL → fixed (R1) |
| same with the fix | not pushed | not in the pushed commit | PASS |
| Android backup (local transport) | no `global.env`, no `linux/`, no secure storage | none of them in the backup; projects and progress present | PASS (after R3) |
| Crashes / ANRs of the app | none | 0 (the only fatal exceptions were `uiautomator`'s own) | PASS |
| Labs regression after the changes | 50/50 | 50/50 | PASS |
