# MOBSEC repair log (round 2)

Round 1 repairs (lab services, x86_64 Linux, Labs tab state, coach accessibility, BKT,
relevance rule, lab terminal folder, double Start, power-cut damage) are in
`reports/mobsec-qa/BUGS_AND_FIXES.md`. Every entry below was reproduced first, fixed, covered
by a test where one can run off-device, rebuilt, and re-checked on the emulator.

## R1 — Project tokens committed and pushed (security, high)

- **Reproduced [host]:** a template project (`.gitignore` = `.env` only) with
  `.mobcode/env` containing `GITHUB_TOKEN=ghp_FAKE…`; the app's commit path (`git add -A && git
  commit` then `git push`) → the pushed commit contains `.mobcode/env` and the token.
- **Root cause:** `.mobcode/env` is where the app tells users to put deploy tokens, but nothing
  ignores it; both the Source control panel (nothing staged → `git add -A`, or "Stage all") and
  the git plugin's "Commit + push" stage everything.
- **Fix:** `app/lib/workspace/git_env.dart` `excludeProjectEnv`: adds `.mobcode/env` to the
  repository's local `.git/info/exclude` (never committed; works for cloned repositories whose
  `.gitignore` is not ours). Prefixed to: commit, Stage all, `git init` (`side_panel.dart`), and
  every git plugin task, local and over SSH (`task_launcher.dart`).
- **Tests:** `app/test/git_env_test.dart` (real git: the leak before, no leak after, one exclude
  line, harmless outside a repo).
- **Device:** init wrote the exclude line; the change list showed 3 files, not the env file; the
  commit holds only `index.html`, `script.js`, `style.css`; `git status --ignored` lists
  `.mobcode/`.
- **Limit:** a file committed before the fix stays tracked.

## R2 — Saving overwrote changes made outside the editor (data loss, high)

- **Reproduced [device]:** `index.html` open; changed outside (`<h1>Live reload works</h1>`); a
  character typed in the editor; Save all → disk = the editor's stale copy + the typed text; the
  external change was gone, no warning. Autosave (1.5 s after typing) does the same.
- **Root cause:** `save()` wrote the buffer without comparing with the disk.
- **Fix:** `OpenDoc.diskText` (content when opened or last saved); before writing, `save()`
  re-reads the file; if it changed and differs from what would be written
  (`changedOnDisk`), an explicit save asks **Overwrite / Reload from disk / Cancel**, and an
  autosave does not write and shows a notice (`editor_screen.dart`, `open_doc.dart`).
- **Tests:** `app/test/open_doc_conflict_test.dart` (4).
- **Device:** dialog shown; *Reload from disk* kept the external version and dropped the typed
  text; *Overwrite* wrote the editor's text.
- **Limit:** an unmodified tab is still not refreshed automatically when the file changes; the
  protection acts at save time.

## R3 — Backups carried tokens and the Linux tree (security/reliability, medium)

- **Found [code]:** no `allowBackup`/rules in the manifest → Android's default backup; Settings'
  global variables (`files/global.env`, plain text, the UI suggests `GITHUB_TOKEN`, API keys)
  and the 300+ MB Linux tree included; with the Linux tree, the backup exceeded the quota.
- **Fix:** `res/xml/data_extraction_rules.xml` (Android 12+) and `backup_rules.xml` exclude
  `global.env`, `linux/` and the secure-storage preferences; referenced in the manifest.
- **Device (bmgr, local transport):** backup succeeded; contents: projects, progress, coach
  files, preferences; **no** `global.env` (fake token absent from the archive), no `linux/`, no
  `FlutterSecureStorage.xml`.

## R4 — IDE notices covered ^C (medium)

- **Reproduced [device, round 1]:** "pylsp is not installed" stayed on screen over the
  terminal's key row until swiped.
- **Root cause:** Flutter 3.44 keeps a SnackBar that has an action until dismissed
  (`persist = persist ?? action != null`); four IDE notices have actions (language server,
  APK ready, server started → PREVIEW, build errors), the last two appear exactly when the
  terminal is in use; floating snackbars sit over the key row.
- **Fix:** `ui/widgets/ide_notice.dart` `ideNotice`: `persist: false`, close icon, floats 80 dp
  higher while the bottom panel is open; used for all four.
- **Tests:** `app/test/ide_notice_test.dart` (4): the notice does not overlap ^C and ^C receives
  taps; it goes away after its duration; it closes at once; settings. The same checks fail on
  the old SnackBar (verified with a temporary copy, then deleted).
- **Device:** "Server started" notice gone after 6 s while the server ran; key row visible.

## R5 — First commit failed on a fresh Linux (medium)

- **Reproduced [device]:** Commit → files staged, no commit; git: "Author identity unknown …
  Please tell me who you are"; no way to fix it from the panel.
- **Fix:** on that error, the panel asks for name and e-mail, saves them with
  `git config --global` (values shell-quoted), retries (`side_panel.dart`).
- **Device:** dialog, commit created with the entered identity, history shows it.

## R6 — Coach: wrong answers shown as the model's (medium)

- **Found [host]:** 50-question evaluation, then the 608-question e2e. Answers labelled
  MOBSEC-SLM that were wrong: a tool check for a tool the question never named ("hidden files"
  → the `file` tool); answers made only of an example sentence; "illegal" refusals on harmless
  questions; flag refusals on lab help questions; "Permission denied" explained as "bash is not
  installed".
- **Fix (`core/slm-runtime/src/grounding.rs`):** tool checks must name a tool in the question
  (also for showing their facts); an answer that is only an example is rejected unless an example
  or usage was asked; the "illegal" refusal needs an attack cue or an outside target, the flag
  refusal a request for the flag/solution (whole words: `flag.txt` is not one); a pasted error
  must be explained by its own error document.
- **Measured:** first version (v7) also rejected 43 good example answers; refined (v8):
  `slm/runs/r5/e2e_grounded_v8.txt`, per-rule breakdown `reports/ai-eval/e2e_v8_rejections.tsv`.
  The new rules reject 1 good and 32 bad answers (fragment 0/17, refusal 0/15, error 1/0; the
  tool rule did not fire on this set). Wrong answers shown as the model's: 13.0 → 7.7 %
  (unseen topics), 17.7 → 14.0 % (unseen phrasings); correct model answers shown: 22.3 → 22.3 %,
  56.0 → 55.7 %; F1 0.749 → 0.766, 0.747 → 0.749; exact unchanged.
- **Tests:** 6 new grounding tests (20 in total, all with the real model).
- **Device:** L01, L04, F05 give the same verdicts as on the host.
- v6 and v7 runs kept; model file unchanged.

## R7 — Untranslated labels (low)

"Valider (3)", "Valider l'index", "MODIFICATIONS", "Ctrl+Maj+P/F/O" in the English UI →
`tr()` with English text. Device: "Commit staged (3)", "CHANGES", "Ctrl+Shift+P".

## R8 — Source control button named by its badge (low, accessibility)

The activity button's accessible name was the badge ("3"). Now one node: "Source control, 3
changes" with a tap action (`side_panel.dart`). Device: "Source control, 1 changes".

## Not fixed

| ID | What | Why not | Workaround / next step |
|---|---|---|---|
| R9 | `git push` to a bare repository on the phone: `[remote rejected] … invalid new value provided` | Likely proot `--link2symlink` with git's receive quarantine (objects moved by hard links); needs proot or git-config work and a test remote | Push to a hosted remote (not testable here) or use `git bundle` |
| R10 | Deploy without `DEPLOY_HOST`: "Bad hostname", rsync code 12 | Deciding which variables a shell command "needs" would misfire | Document the variables in the plugin page |
| R11 | Coach gives no lab hints; adds little over the KB | Needs knowledge-base content and/or retraining | See `MOBSEC_AI_EVALUATION.md` §6 |
| R12 | Both ABIs' native libs in each APK | Harmless; build configuration change | `abiFilters` per build |
| — | Live reload after an editor save not observed | My test input failed; external edits need Reload by design | Re-test by hand |
| — | "1 changes" wording | Cosmetic | — |

## Test-harness corrections (not app defects)

- The conformance bench gained a device backend (`CONF_BACKEND=device`); three expected strings
  updated to the English templates.
- `tools/qa/push_inapp.sh` replaces the scratch wrapper; it binds the projects folder like the
  app. Files written through adb need the app's SELinux categories (the harness relabels).
- `tools/qa/coach_eval.py`: French label list updated ("Ce que l'application a vérifié").
- The `bad object HEAD` seen through the harness was the harness's mount view; the app's own
  git reads the repository (history shown in the app).
