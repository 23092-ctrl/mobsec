# MOBSEC audit: architecture, feature inventory, baseline

Dec 19, 2026, branch `qa/1.0.1-lab-lifecycle`. Companion reports: `MOBSEC_TEST_PLAN.md`,
`MOBSEC_TEST_REPORT.md`, `MOBSEC_REPAIR_LOG.md`, `MOBSEC_AI_EVALUATION.md`,
`MOBSEC_RELEASE_READINESS.md`. Earlier round (same day): `reports/mobsec-qa/`.

Evidence tags used in all six reports: **[device]** observed on the Android emulator through the
app, **[auto]** automated test, **[bench]** scripted run inside the app's Linux on the device,
**[host]** run on the development laptop, **[code]** read from the source, **[inferred]** not
executed.

## 1. Architecture (as implemented) [code]

| Layer | Implementation |
|---|---|
| App | Flutter 3.44 (`app/`), one APK; package `dev.mobsec.app`; MOBSEC screens in `app/lib/mobsec/`, the IDE (from MobCode) in `app/lib/ui`, `run`, `plugins`, `workspace`, `lsp`, `debug` |
| Native core | Rust `core/slm-runtime` (int8 transformer, tokenizer, BM25, coach protocol, grounding) exposed by `core/mobsec-ffi` as `libmobsec_core.so` (C ABI, Dart FFI) |
| Model | `app/assets/mobsec/mobsec-slm.mbai`, 7.47M parameters (d 256, 8 layers, 8 heads, ctx 384, vocab 4096), SHA-256 `b48fd529…7b5845`, unchanged |
| Linux | Alpine 3.24 minirootfs (downloaded once, SHA-256-pinned per ABI) run by Termux's proot, shipped as `lib*.so` in `jniLibs/<abi>/` (the only executable location an Android 10+ app owns); `--link2symlink -0`; projects dir bound at the same path |
| Process model | `LinuxEnv.run` / IDE runs: proot `--kill-on-exit` (children die with the command); `LinuxEnv.spawn`: detached proot without it, for lab services |
| Labs | 50 `.tar.gz` in the APK (SHA-256 checked on install), extracted to `/root/labs/<id>`; services started by `start.sh`; flags checked against SHA-256 |
| Progress | BKT per skill (13 skills), JSON in app storage; receipt = canonical JSON + SHA-256 (`receipt.dart`, `tools/verify_receipt.py`) |
| IDE | 228 declarative plugin manifests (`assets/plugins_bundle.json`): 74 languages, 67 frameworks, 62 tools, 25 deploy targets; tasks are shell command templates resolved by `resolveTask` (values shell-quoted) |
| Preview | Built-in static server on 127.0.0.1 (random port, live reload on editor save) or the project's own dev server; Android WebView; optional LAN share (opt-in TCP relay on all interfaces) |
| Git | Alpine's git in the proot, driven by the Source control panel and the git plugin |
| Deploy | Plugin tasks wrapping each provider's CLI (`vercel`, `rsync`/`ssh`, `git push`, …); nothing deploys without the user running the task |
| Docker | **No Docker on the device.** No image download, layer extraction or registry code exists. Docker plugins run the `docker` CLI on a linked SSH host (`target: remote`) or over `ssh "$DEPLOY_HOST" docker …` |
| Secrets | SSH passwords/keys: `flutter_secure_storage` (Android Keystore). Settings "global variables" (API keys, tokens): plain text `files/global.env`. Project variables: `.mobcode/env` in the project |

## 2. Feature inventory and baseline (status before this round's fixes)

Baseline = state of `98e5555` (start of this round), established by testing, not by reading.

| # | Feature | Baseline status | Evidence |
|---|---|---|---|
| 1 | 19 lessons, EN/FR | PASS (count, links, one lesson driven) | round 1 [device] |
| 2 | 50 labs inside the app's Linux | PASS 50/50 | round 1 [bench] |
| 3 | Lab service lifecycle | PASS (fixed in round 1) | round 1 [device] |
| 4 | Linux environment (x86_64 and arm64) | PASS (x86_64 device; arm64 phone earlier) | round 1 [device] |
| 5 | MOBSEC-SLM on device, offline | PASS (runs); usefulness not measured independently | round 1 [device] |
| 6 | Grounding | PARTIAL: wrong answers still shown as the model's | round 1 [device][host] |
| 7 | IDE: languages beyond Python | NOT TESTED | — |
| 8 | IDE: web preview | NOT TESTED | — |
| 9 | IDE: plugins | NOT TESTED | — |
| 10 | IDE: git | NOT TESTED | — |
| 11 | IDE: deployment | NOT TESTED | — |
| 12 | IDE: notices vs terminal keys | FAIL (covers ^C) | round 1 [device] |
| 13 | Skill tracking (BKT) | PASS (fixed in round 1) | [auto] |
| 14 | Verify receipt | PASS | round 1 [device][auto] |
| 15 | Offline | PASS after setup | round 1 [device] |

## 3. Findings of this round (details in `MOBSEC_REPAIR_LOG.md`)

| ID | Severity | Finding | Status |
|---|---|---|---|
| R1 | High (security) | `.mobcode/env` (tokens) was staged by `git add -A` and pushed: templates ignore `.env` only | Fixed, verified |
| R2 | High (data loss) | Saving an editor tab silently overwrote a file changed outside the editor (git pull, terminal, formatter); autosave did it without a keystroke on save | Fixed, verified |
| R3 | Medium (security) | Android backup included `global.env` (tokens in plain text) and the Linux tree | Fixed, verified |
| R4 | Medium | Four IDE notices with actions never auto-dismissed and covered the terminal key row (^C) | Fixed, verified |
| R5 | Medium | First commit always failed on a fresh Linux: no git identity, no prompt | Fixed, verified |
| R6 | Medium | Coach: wrong model answers shown (unnamed tool check, example fragments, misplaced refusals, wrong error explained) | Fixed (4 grounding rules), measured |
| R7 | Low | Untranslated French labels in the English UI (commit button, "MODIFICATIONS", "Ctrl+Maj+…") | Fixed, verified |
| R8 | Low (a11y) | Source control button announced as its badge number | Fixed, verified |
| R9 | Medium | `git push` to a remote on the phone itself is rejected (`invalid new value provided`) under proot | Reproduced, not fixed |
| R10 | Low | Deploy without `DEPLOY_HOST`: error is rsync's ("Bad hostname", code 12), not "set DEPLOY_HOST" | Reproduced, not fixed |
| R11 | High (product) | The coach adds little over its own knowledge base; never gives lab hints | Measured, not fixed (needs content/model work) |
| R12 | Info | Both APKs ship both ABIs' native libraries (~1 MB unused each) | Observed |
| R13 | Not reproduced | First `apk add build-base gdb` reported "2 errors" once | Clean reinstall exits 0 |

## 4. Security observations without a defect [code][auto]

- Task command construction: every `${file}`-style value is single-quoted; hostile file names
  (quotes, `$( )`, backticks, newlines) run as data: `app/test/resolve_task_injection_test.dart`.
- Static preview server: loopback only, rejects `..`, `\` and NUL in paths (`static_server.dart`,
  existing tests).
- LAN share binds all interfaces by design, only on explicit user action, no authentication: a
  shared dev server is reachable by anyone on the same Wi-Fi while shared. Templates' dev servers
  (Express) listen on `0.0.0.0` too, so they are reachable from the LAN while running.
- Plugins are bundled JSON, no third-party code is loaded at runtime; a plugin's commands run
  with the app's Linux user, like the terminal.
- proot is not a sandbox: processes run as the app's Android UID with fake root; Android's app
  sandbox is the real boundary.
