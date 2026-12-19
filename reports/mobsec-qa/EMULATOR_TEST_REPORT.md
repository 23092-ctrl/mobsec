# Emulator test report

## 1. Environment

| Item | Value |
|---|---|
| Host | Arch Linux, Intel i5-1135G7 (4 cores / 8 threads, AVX2), 8 GB RAM |
| Android SDK | `~/Android`: emulator, platform-tools (adb), build-tools, NDK, cmdline-tools; Gradle via Flutter |
| AVD | `mobcode_test` (existing) |
| System image | `system-images/android-34/google_apis/x86_64`, build `google/sdk_gphone64_x86_64/emu64xa:14/UE1A.230829.050/12077443:userdebug` |
| Android / API | 14 / 34 |
| ABIs | `x86_64,arm64-v8a` (ARM via `libndk_translation`) |
| RAM | launched with `-memory 2048` (MemTotal 2,534,552 kB) |
| Storage | data partition 6 GB (5.8 GB usable) |
| Options | `-gpu host -no-snapshot -no-audio -no-boot-anim`; from the second boot on, `-qemu -cpu host` so the guest sees AVX2 (needed by Alpine x86_64's john, see §6) |
| First boot | `-wipe-data`: a clean device |
| Root | `adb root` (userdebug image), used only by the test harnesses to run commands *as the app's own UID* inside the app's Linux |
| APK under test | release build, `--target-platform android-x64`, app 1.0.0 → 1.0.1 during the round (fixes reinstalled with `adb install -r`, keeping data) |

Why x86_64 and not arm64: an arm64 system image does not run on this x86_64 host. MOBSEC's
Linux environment was arm64-only; it now also supports x86_64 (`BUGS_AND_FIXES.md` B2), so the
emulator runs the real proot and Alpine, not a stub. The phone build (arm64) was rebuilt from the
same sources; the arm64-specific parts (Termux proot aarch64, Alpine aarch64) were tested on a
real phone before this round (linux-01 and the coach's tool install).

## 2. Installation and launch

| Step | Result |
|---|---|
| `adb install` on a wiped device | Success; `primaryCpuAbi=x86_64`, versionName 1.0.0 |
| First launch | Home: "Set up your Linux", "Next for you: Find the hidden file", 0/0/0 (screenshot `01_home_first_launch`) |
| Linux setup (online) | Alpine 3.24.2 x86_64 downloaded, SHA-256 checked, extracted: 16.8 s; "Ready · 11 MB used" (`02_linux_installed`) |
| Install all labs | 50 labs in 13 s, "All 50 labs are installed." (`04_labs_installed`) |
| Toolbox starter kit (online) | Installed; all 11 lab tools checked present in the app's Alpine (`06_starter_kit_done`) |

## 3. End-to-end scenarios

| # | Scenario | Result | Evidence |
|---|---|---|---|
| 1 | Navigate Home, Learn, Labs, Coach, Linux, Profile, Toolbox, Verify, lab pages, lesson pages, terminals | PASS | screenshots |
| 2 | Lesson *Search, filter, count: pipes*: commands, quiz wrong → "Not quite. Try again.", right → explanation; lesson counted on Profile | PASS | `12_lesson_pipes`, `13_lesson_quiz` |
| 3 | Lab web-01 from the UI: Start → Terminal → `curl` → **failed** (server dead) | **FAIL → fixed (B1)** | `bug2_web01_server_dead` |
| 4 | Same after the fix: `curl …/robots.txt` → `Disallow: /admin-7f3/`, admin page → flag; flag typed in the lab page → "Correct! Lab solved. First lab solved, Solved with no hint and no wrong flag" | PASS | `08_web01_fixed_service` |
| 5 | Lab net-01 offline from the UI: Start → Terminal → `echo HELLO \| nc -w 2 127.0.0.1 9001` → service answers; wrong flag → "Incorrect flag…"; right flag → "Correct! … First unguided challenge" | PASS | (flag screenshots kept out of the repository) |
| 6 | All 50 labs inside the app's Linux (`tools/qa/inapp_labs.py`) | 50/50 PASS | `evidence/inapp_labs_run2.*`, `LABORATORY_RESULTS.csv` |
| 7 | Linux environment checks inside the app's Alpine (`tools/qa/linux_env_checks.sh`) | 28/28 PASS | `evidence/linux_env_checks.txt` |
| 8 | Coach: 44 questions offline through the UI | see `MODEL_EVALUATION.md` | `model/` |
| 9 | Profile: 13 skills with BKT estimates, achievements | PASS (estimates corrected, B5) | `16_profile_offline` |
| 10 | Verify: list, SHA-256, QR; Save via the Android file picker; pulled file VALID; QR decoded → byte-identical, VALID | PASS | `17_verify_offline`, `evidence/receipt*` |
| 11 | Process death: `am kill` in background → cold start → progress, lessons, achievements, skills intact | PASS | `18_after_process_death` |
| 12 | Labs tab after installing Linux, no restart | **FAIL → fixed (B3)** → PASS on a fresh install | `bug1_labs_stale_linux_state`, `19_labs_after_linux_install_no_restart` |
| 13 | Linux install interrupted during download (force-stop) → relaunch | PASS: "Linux is not installed yet", install works | log in this report |
| 14 | Half-extracted rootfs without the ready marker → relaunch | PASS: reported not installed; reinstall gives a working shell | log in this report |
| 15 | Critical memory trim, then a coach question | PASS (answered in 3.8 s) | `model/lowmem.jsonl` |
| 16 | Accessibility: coach answers' source exposed to screen readers | **FAIL → fixed (B4)** → PASS | UIAutomator dumps |
| 17 | Lab lifecycle: Start twice, Reset, stop command, app force-stop, Start after relaunch (process lists checked each time) | **FAIL → fixed (B8)** → PASS: one proot + one server per start, nothing left after stop | `BUGS_AND_FIXES.md` B8 |
| 18 | Damaged rootfs (0-byte shell) detected at start | **FAIL → fixed (B9)** → PASS | `BUGS_AND_FIXES.md` B9 |
| 19 | IDE: new Python project from the template; Run file → prepare step builds `.venv` and installs requirements; output streamed; "Hello, my-project!", code 0 | PASS | IDE screenshots (scratch) |
| 20 | IDE: long-running program with a child process; proot runs with `--kill-on-exit`; `^C` → KeyboardInterrupt, code 130, the child is gone too | PASS | process lists |
| 21 | IDE: project still listed and reopened after an app restart | PASS | |
| 22 | All 50 labs again on the final build (starter kit installed through the app's Toolbox) | 50/50 PASS | `evidence/inapp_labs_run3.*` |

## 4. Crashes, ANRs and Logcat

- Crash buffer (`logcat -b crash`): **empty** in every session
  (`evidence/logcat_crash_buffer*.txt`).
- `ANR in dev.mobsec` / `FATAL EXCEPTION`: **0** across three sessions (app-related lines kept in
  `evidence/logcat_session*_app.txt`; the full logs were 32 MB).
- Only warnings: system frame-timing messages during keyboard animations, and one
  `WindowManager` warning when the activity was finishing.

## 5. Performance (measured on this emulator)

| Measure | Value |
|---|---|
| Cold start (`am start -W`, TotalTime) | 2.7 s offline, 1.9 s after a process kill, 1.6–1.9 s typical; 5.9–9.6 s for the first launch after an install or a boot |
| Warm start | 1.4 s |
| Coach ready after cold launch | ≤ 7.0 s |
| Coach answer on screen | median 7.05 s (3.5–11.1 s), UI polling included |
| Memory (PSS) | ~102 MB idle, 110–113 MB while answering, ~125 MB on the first launch |
| CPU while answering | ~90% of one core for ~1.5 s |
| 50 labs (reset + start service + solve + stop) | 84 s in total; slowest pass-02 (hydra) 7.8 s, web-02 (ffuf) 7.0 s |
| APK size | 20.2 MB (x86_64), 20.0 MB (arm64) |
| Installed | app 46 MB; data 335 MB with Alpine and the starter kit (Alpine alone 11 MB, labs 3.9 MB) |
| Stability | ~140 coach questions, two full lab runs, repeated navigation and restarts: no crash, no ANR |

No performance targets were set before measuring; none are claimed.

## 6. Emulator-specific notes

- **AVX2:** Alpine x86_64's `john` refuses to run without AVX2 ("Sorry, AVX2 is required for
  this build"). The emulator's default virtual CPU hides AVX2; with `-qemu -cpu host` it is
  exposed and pass-01/pass-04 pass. Affects only x86_64 devices without AVX2; phones are arm64.
- **Tool catalogue:** compatibility facts say `arch=aarch64` (the catalogue is built from Alpine
  aarch64). True on phones, not on this emulator.
- **Typing:** `adb input text` cannot type accents or apostrophes.
- **Not tested here:** hardware-specific behaviour of real phones (thermal limits, vendor
  battery killers, other Android versions), TalkBack itself (only the accessibility tree was
  checked), the share sheet's target apps.
