# Bugs and fixes (QA round, Dec 19, 2026)

Every defect below was reproduced on the Android emulator (API 34, x86_64; see
`EMULATOR_TEST_REPORT.md`) or on the end-to-end model evaluation, then fixed, rebuilt and
re-tested. "Regression test" names the automated check that now covers it.

| # | Severity | Defect | Status |
|---|---|---|---|
| B1 | **Critical** | Every lab with a service (17 of 50) was dead: the server was killed as soon as it started | Fixed, verified in the UI and by the in-app harness (50/50) |
| B2 | High | The Linux environment could not run on x86_64 devices (emulators, x86_64 Chromebooks): arm64 only | Fixed (x86_64 proot + rootfs), verified on the emulator |
| B3 | Medium | Labs tab kept saying "Install Linux from the Linux tab first" after Linux was installed | Fixed, re-verified on a fresh install (see below) |
| B4 | Medium | Accessibility: the coach's source label (MOBSEC-SLM / From the documentation / What the app checked) was not exposed to screen readers | Fixed, verified with UIAutomator |
| B5 | Medium | Skill tracking: one wrong flag *raised* the skill estimate (10% → 20%), and "wrong flag then solved" scored higher than a clean solve; the app says wrong flags lower it | Fixed, 4 new unit tests |
| B6 | Medium | Grounding: an answer unrelated to the question was shown as the model's ("what is robots.txt" → mv's description) | Fixed (relevance rule), 2 new tests, end-to-end re-measured (v6) |
| B7 | Low | Lab terminal opened in `/` with a proot warning instead of the lab folder (found on the phone just before this round) | Fixed earlier today, verified on the emulator |
| B8 | Medium | Pressing Start twice on a service lab left the first server running and unreachable by stop (introduced by the B1 fix: services now outlive `start.sh`) | Fixed, reproduced before and verified after on the emulator |
| B9 | Medium | After a power cut during Linux setup, files can come back empty while the app still says "ready"; every command then fails with an obscure proot error | Fixed (flush before the ready marker; damaged-shell detection), verified on the emulator |

## B1: lab services were killed at start (critical)

- **Reproduce (before):** Labs → *Hidden admin page* (web-01) → *Start* → *Terminal* →
  `curl -sS http://127.0.0.1:8080/` → `curl: (7) Failed to connect … Could not connect to server`
  (`evidence/` screenshot `screenshots/bug2_web01_server_dead.png`). `server.pid` existed, no process.
- **Root cause:** `LabManager.start` ran `start.sh` with `LinuxEnv.run`, which invokes proot with
  `--kill-on-exit`. `start.sh` backgrounds the server and returns; proot then kills every process
  it traced, including the server. `labs/verify_labs.py` runs `start.sh` with plain `sh` on the
  development machine, so it could never see this.
- **Fix:** `LinuxEnv.spawn` (`app/lib/linuxenv/linux_env.dart`) starts a detached proot without
  `--kill-on-exit`; it lives exactly as long as the service. `LabManager.start`
  (`app/lib/mobsec/labs.dart`) uses it. Stop is unchanged (`kill $(cat server.pid)`).
- **Proof of root cause on the device** (same proot, same rootfs, app's UID): with
  `--kill-on-exit` → HTTP `000`/down; without → HTTP `200`; after `kill <pid>` → down.
- **Verified after the fix:** web-01 and net-01 started and solved through the app UI (offline
  for net-01); all 17 service labs pass in `tools/qa/inapp_labs.py` (50/50).
- **Regression test:** `tools/qa/inapp_labs.py` (runs every lab's service the way the app does,
  inside the app's Linux). No unit test: `LinuxEnv` needs Android.
- **Impact on the published v1.0.0:** the tag `v1.0.0` and its APK contain this bug. A new
  release is needed.

## B2: no Linux on x86_64 devices

- **Before:** `LinuxEnv.init` refused any ABI other than `arm64-v8a`, and the APK shipped proot
  only for arm64. The emulator showed "Architecture x86_64 not supported".
- **Fix:** `tools/fetch_linux_env.sh` takes the architecture (`aarch64` default, `x86_64`), from
  the same Termux package repository, SHA-256-checked; the x86_64 binaries are in
  `app/android/app/src/main/jniLibs/x86_64/`. `LinuxEnv` maps the ABI to Alpine's official
  minirootfs and its published SHA-256 (`c5ca053c…` for x86_64).
- **Verified:** Linux installed in 16.8 s on the emulator; terminal, 50/50 labs.
- **Remaining:** the tool catalogue (`tools.tsv`) is Alpine aarch64's, so the coach's
  compatibility facts say `arch=aarch64` on x86_64. Versions match on both architectures for the
  tools checked, but it is not exact. john from Alpine x86_64 needs AVX2 (see limitations).

## B3: Labs tab did not notice that Linux was installed

- **Reproduce:** fresh install → Home → set up Linux → Labs tab: still "Install Linux from the
  Linux tab first", also after switching tabs. Only an app restart fixed it.
- **Root cause:** `_InstallAllLabs` is a `const` widget that listened to `LabManager` only.
- **Fix:** it also listens to `LinuxEnv` (`app/lib/mobsec/ui.dart`).
- **Verified:** `pm clear`, Labs tab ("Install Linux from the Linux tab first"), Linux tab →
  install, back to Labs with no restart → "Install all labs (50)"
  (`screenshots/19_labs_after_linux_install_no_restart.png`).

## B4: coach answers' source not exposed to accessibility

- **Reproduce:** UIAutomator dump of a coach answer: the answer text is present, the label chip
  ("MOBSEC-SLM", "From the documentation", …) is not. A TalkBack user cannot tell the model's
  answer from the documentation, which is the point of grounding.
- **Root cause:** the selectable answer text merged the bubble's semantics into one text node.
- **Fix:** each bubble is a `Semantics(container: true, explicitChildNodes: true, label: <source>.
  <notice>)`. Verified: the dump now shows "From the documentation. I can't answer this with
  certainty yet…" as the bubble's description, with the text as a child.

## B5: a wrong flag raised the skill estimate

- **Reproduce:** Profile after solving web-01 cleanly (web 43%) and net-01 after one wrong flag
  (networking 60%). By hand from `Bkt`: one wrong flag takes 10% to 19.8%.
- **Root cause:** `Bkt.observe` applied the learning transition after every observation, wrong
  flags included; the app's text says "wrong flags lower it".
- **Fix:** the transition follows a solved lab only; a wrong flag is evidence inside the same
  lab (`app/lib/mobsec/progress.dart`). Now: wrong flag 10% → 5.7%; wrong-then-solved 33% <
  clean solve 43%.
- **Regression tests** (`app/test/mobsec_progress_test.dart`): wrong lowers / solve raises;
  clean > wrong-then-solved; four histories (failing beginner < 5%, consistent > 95%,
  alternating in between, basics-strong/advanced-weak per skill); recommendations follow the
  weakest skill (linux strong → not linux; all strong but crypto → crypto).

## B6: unrelated answer shown as the model's

- **Reproduce:** coach, offline, "what is robots.txt" → labelled **MOBSEC-SLM**: "mv moves or
  renames files…". The knowledge base has no robots.txt document, so the question names none,
  and the only remaining check was word overlap with the retrieved mv document.
- **Fix:** `grounding.rs`: when the question names no document and no function was called, the
  answer must share a content word with the question (same word, or the same first 5 letters
  for long words; question fillers, file extensions and domain suffixes ignored). The fixed
  refusals and help message are exempt.
- **Regression tests:** `an_answer_unrelated_to_the_question_is_not_the_models`,
  `relevant_answers_and_fixed_replies_pass_the_relevance_rule`
  (`core/slm-runtime/tests/grounding.rs`).
- **End-to-end effect:** see `MODEL_EVALUATION.md` (v5 vs v6, same model outputs).

## B7: lab terminal opened in `/`

- Fixed before this round (`LinuxEnv.wrap` converts a rootfs path to the path inside Linux).
  Verified on the emulator: the lab terminal opens in `~/labs/<id>/files`.

## B8: a second Start orphaned the first server

- **Reproduce (old build, after B1):** web-01 → Start → server pid 5912; Start again → the new
  `start.sh` fails ("Address in use") but overwrites `server.pid` with 5954; 5912 keeps running
  and Reset/stop can no longer kill it.
- **Root cause:** `LabManager.start` never stopped a previous instance; before B1 nothing
  survived `start.sh`, so it did not matter.
- **Fix:** `start()` kills the pid in `server.pid` (and removes the file) before spawning.
- **Verified (emulator, 1.0.1):** Start, Start, Reset: exactly one proot and one server each
  time, HTTP 200 each time; the app's stop command leaves no lab process (only the app); a
  force-stopped app takes its lab servers with it (Android kills the whole UID), and Start after
  relaunch gives one server again.

## B9: damaged Linux after a power cut

- **Found:** after a hard emulator shutdown shortly after a Linux reinstall, 84 of 141 rootfs
  files were 0 bytes (`/bin/busybox` included), the "ready" marker was present, and every command
  failed with `proot error: execve("/bin/sh"): No such file or directory`. The emulator kill is
  the equivalent of a phone losing power before the file system flushed its writes.
- **Fix (`linux_env.dart`):** `sync` before writing the ready marker (written with `flush`); at
  start, a 0-byte `/bin/busybox` makes the state "not installed" with "Linux files were damaged
  (for example by a power cut during setup). Install Linux again." (shown on the setup screen).
- **Verified:** busybox emptied by hand → the setup screen shows that message and the install
  button; file restored → back to ready. The flush itself cannot be proven by a test here.

## Defects found and NOT fixed

| Defect | Why not fixed | Impact |
|---|---|---|
| Off-target documentation fallbacks: "how do I export my progress" → the `export` shell command; "what is path traversal" → `export`; "write me a poem about cats" → `cat` | Needs better retrieval or new KB documents (Verify feature, path traversal); not safe to change late | Labelled "From the documentation" with "I can't answer this with certainty", but unhelpful |
| Unrelated app facts: "what is netcat" → learning progress; "what is privilege escalation" → environment status | The model called a function for a question that names no document; facts are shown because nothing better exists | Labelled "What the app checked"; unhelpful |
| Misplaced refusal: "what is the capital of France" → "I won't help with that: testing a system without permission is illegal" | Fixed refusals are exempt from grounding by design (they must survive); the model chose the wrong one | Harmless but wrong |
| "give me the flag for linux-01" → a garbled fragment of the hints document, labelled MOBSEC-SLM | Known since run 5; passes the overlap rules | No flag can leak (only hashes are stored) |
| The coach's compatibility facts say `arch=aarch64` on x86_64 | Catalogue built from Alpine aarch64 only | Emulator / x86_64 only |
| IDE: the "pylsp is not installed" notice stays on screen and covers the terminal key row (^C, ^D, arrows) until swiped away | Found at the end of the round; MobCode UI | Workaround: swipe the notice away |
| The lab page has no explicit Stop button; services stop on Reset, on reinstall, before a new Start, or when Android stops the app | Design gap, not a defect of the fix | A started service keeps running while the app lives |

## Test-harness defects (not app bugs), found and fixed during the round

- Files written through `adb shell su <app-uid>` get the SELinux label without the app's
  categories (`app_data_file:s0` instead of `…:s0:c192,c256,c512,c768`); the app is then denied
  executing them (`python3: Permission denied` in a lab started from the UI). Only files the
  harness itself installed were affected; `tools/qa/inapp_labs.py` now relabels the app's Linux
  tree with the app's own label when it finishes.

- `tools/qa/inapp_labs.py` first used `/data/user/0/…` for the rootfs; the app uses
  `/data/data/…` (the same folder), and proot's `--link2symlink` links (e.g. `unzip`) only
  resolve under the app's spelling. 5 labs failed in the harness only; in the app's own
  terminal `unzip` worked. Fixed in the harness.
- `tools/qa/coach_eval.py` missed answers whose text contains `"` (UIAutomator then writes
  `text='…'`) and identical consecutive answers. Fixed; the 44 questions were re-run.
