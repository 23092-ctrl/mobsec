# MOBSEC test report (round 2)

## 1. Environment

| Item | Value |
|---|---|
| Host | Arch Linux, Intel i5-1135G7 (AVX2), 8 GB RAM; Flutter 3.44.2; Rust stable; Android SDK, NDK, emulator |
| Emulator | AVD `mobcode_test`, `google_apis` x86_64, Android 14 / API 34, ABIs `x86_64,arm64-v8a` (ARM translation), 2 GB RAM, 6 GB data, `-gpu host -qemu -cpu host` (AVX2 exposed) |
| Physical phone | **None connected this round** (`adb devices`: emulator only). Nothing here was run on a phone |
| Builds | release APKs, version 1.0.1 (17); x86_64 build for the emulator, arm64 build for phones (same sources) |
| Network | on for package installs and the git/deploy error tests; offline tests are round 1's |

ABI picture:

| Component | arm64-v8a | x86_64 | How verified |
|---|---|---|---|
| Flutter engine / Dart AOT | per-ABI APK | per-ABI APK | build |
| `libmobsec_core.so` (Rust: model, grounding) | yes | yes | x86_64 ran on the emulator; arm64 on the phone in round 0 |
| proot, loader, talloc, android-shmem (Termux) | yes | yes (added in round 1) | x86_64 on the emulator |
| Alpine rootfs | aarch64 | x86_64 (per-ABI URL and SHA-256) | x86_64 on the emulator |
| Tool catalogue (`tools.tsv`) | aarch64 facts | same file (facts say aarch64) | known limitation |
| Alpine x86_64 `john` | — | needs AVX2 | emulator needs `-cpu host` |

Each APK also contains the other ABI's `jniLibs` (≈1 MB unused): `jniLibs` are not filtered by
Flutter's `--target-platform`.

## 2. What was executed this round

| Area | How | Result |
|---|---|---|
| Languages (11) in the app's Linux | conformance bench, device backend | 11/11 scenarios pass (one first-run apk error not reproducible) — `reports/mobsec-qa/ide/conformance_device*.txt` |
| IDE UI: projects, run, terminate, preview, port conflict, edit/reload, static preview, save conflict, git, deploy, plugins, labels | adb + UIAutomator, screenshots | see `MOBSEC_TEST_PLAN.md` §B (screenshots in `reports/mobsec-qa/ide/screenshots/`) |
| Coach, 50 questions × 3 conditions | host, same Rust code | `MOBSEC_AI_EVALUATION.md` |
| Coach grounding v8, 608 questions | host | `slm/runs/r5/e2e_grounded_v8.txt` |
| Coach v8 on the device | 5 questions through the UI | same verdicts as host (L01, L04, F05) |
| Backups | `bmgr` local transport, archive listed | secrets and Linux excluded |
| 50 labs | `tools/qa/inapp_labs.py` in the app's Linux | 50/50 (`evidence/inapp_labs_run4.*`) |
| Crashes / ANRs | logcat, crash buffer | 0 for the app; 3 fatal exceptions were `uiautomator`'s own |

## 3. Automated tests (final code)

| Suite | Result |
|---|---|
| Flutter (`flutter test`, all) | **138 passed, 5 skipped** (pre-existing MobCode tests needing tools absent here). New this round: `ide_notice_test` 4, `git_env_test` 3, `resolve_task_injection_test` 3, `open_doc_conflict_test` 4 |
| Rust (`cargo test -p slm-runtime -p mobsec-ffi`) | **31 passed** |
| Grounding with the real model (`--include-ignored`) | **20/20** (6 new) |
| Dart coach tests on the rebuilt host library | 4/4 |
| `flutter analyze` | 4 pre-existing info notes, no errors |
| `labs/verify_labs.py` (host) | 50/50 (earlier today; labs unchanged since) |

## 4. Results by feature

| Feature | Status | Evidence |
|---|---|---|
| Lessons (19, EN/FR) | PASS (one lesson driven; French UI not walked) | round 1 |
| Labs (50) in the app's Linux | PASS 50/50 | [bench] run4 |
| Lab services start/stop/restart | PASS | round 1 [device] |
| Linux env (install, recovery, 28 checks) | PASS | round 1 [device] |
| IDE — Python, Node/Express, TypeScript, C, Java, Rust, Go, PHP, Ruby, Lua, shell | PASS | [bench] + UI for Python, Express |
| IDE — other 63 language plugins | NOT TESTED | — |
| IDE — process termination (^C, child cleanup) | PASS | round 1 [device], B5 |
| IDE — web preview (dev server, static, port conflict, reload) | PASS (live reload on editor save NOT TESTED) | B3–B7 |
| IDE — save safety (external changes) | PASS after fix | B8–B9 |
| IDE — notices vs terminal keys | PASS after fix | B10, [auto] |
| IDE — plugins (activate, deactivate, tools state) | PASS | B21–B23 |
| IDE — git local (init, commit, identity, branch, history, ignore tokens, unreachable remote) | PASS after fixes | B11–B15, B17 |
| IDE — git push to a hosted remote | BLOCKED (no disposable remote/credentials) | — |
| IDE — git push to a remote on the phone | FAIL (R9) | B16 |
| IDE — deploy | PARTIAL: failure path only (rsync without host); real providers BLOCKED (external publishing not allowed) | B19–B20 |
| Docker | Not on the device by design: remote SSH host only; NOT TESTED (no host) | [code] |
| Coach (model + grounding) | PARTIAL: local, offline, stable; adds little over its KB; no lab hints | AI report |
| Skill tracking | PASS | round 1 [auto][device] |
| Verify receipts | PASS | round 1 |
| Offline | PASS after setup | round 1 |
| Backups exclude secrets | PASS after fix | [device] |
| Accessibility of coach and Source control labels | PASS after fixes | [device] |

## 5. Unresolved defects and limits

R9 local push, R10 deploy message, R11 coach value and hints, R12 APK size; live reload on
editor save untested; 63 language plugins untested on the device; no physical-phone run of any
1.0.1 change; TalkBack itself not used (accessibility tree only).
