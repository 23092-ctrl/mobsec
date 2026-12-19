# Offline test report

## Conditions

- Device: Android emulator, API 34, x86_64 (configuration in `EMULATOR_TEST_REPORT.md`).
- **One-time preparation, online** (these need the network by design and are documented as such):
  1. install the APK;
  2. Linux tab → install Alpine Linux (3.8 MB download from `dl-cdn.alpinelinux.org`, SHA-256
     checked, 16.8 s);
  3. Labs → *Install all labs* (no network: the 50 archives ship inside the APK; 13 s);
  4. Toolbox → *Install the starter kit* (Alpine's package manager downloads the tools).
- **Then the network was removed:**
  ```
  adb shell svc wifi disable
  adb shell svc data disable
  ```
  and the state was checked, not assumed:
  - `dumpsys connectivity` → `Active default network: none` (saved in
    `model/network_state.txt` for the coach runs);
  - `ping -c 1 -W 2 8.8.8.8` from the device → fails;
  - inside the app's Linux: `wget http://dl-cdn.alpinelinux.org/` → `bad address` (no DNS);
  - the coach's own environment check reported `online=no` (question S03 in
    `MODEL_EVALUATION.md`).
- The network stayed off across emulator reboots (Wi-Fi and data disabled persist); it was
  checked again before each session.

## Results with no network

| Feature | Test | Result | Evidence |
|---|---|---|---|
| App start | Cold start offline: 2.7 s (and 1.9 s after a process kill) | PASS | `am start -W` output |
| Lessons | Opened *Search, filter, count: pipes*; quiz: wrong answer → "Not quite. Try again.", right answer → explanation | PASS | screenshots `12_lesson_pipes`, `13_lesson_quiz` |
| Labs (files) | linux and forensics labs run in the app's Linux | PASS | `evidence/inapp_labs_run2.csv` (whole run offline-capable; services on 127.0.0.1) |
| Labs (services) | net-01 started from the UI, `echo HELLO \| nc -w 2 127.0.0.1 9001` in the lab terminal → the service answered; wrong flag rejected, right flag accepted | PASS | screenshot `14_net01_offline` (flag cropped from the report) |
| Linux environment | 28 checks inside the app's Alpine (files, permissions, processes, pipes, python3, loopback TCP server, archives, tools, errors) | PASS 28/28 | `evidence/linux_env_checks.txt` |
| MOBSEC-SLM | 44 questions typed into the app; every one answered on the device | PASS | `model/answers.jsonl`, `model/run.log` |
| Local knowledge | Documentation excerpts and lessons shown in answers | PASS | same |
| Progress / skill tracking | Solves, wrong flag, lesson, achievements recorded; survived a process kill | PASS | `18_after_process_death` |
| Receipt export | Verify screen → *Save the receipt* (Android file picker, Downloads) | PASS | `evidence/receipt.json` |
| Receipt verification | `tools/verify_receipt.py` on the exported file → VALID; QR code decoded from the screen → byte-identical, VALID | PASS | `evidence/receipt_tests.txt` |

## What needs the internet

| Needs internet | When | Note |
|---|---|---|
| Installing Alpine Linux | Once | 3.8 MB, SHA-256-pinned |
| Installing tools (starter kit, Toolbox, the coach's "Yes, install …") | Each new tool | Alpine's package manager. Offline, the coach still proposes but says "You are offline: connect to the internet once to install it" |
| Nothing else found | | |

No feature advertised as offline contacted a server in these tests. I did not capture packets
(the emulator was disconnected instead), so the evidence is that everything worked with no
network available, not a traffic log. The app's code has two network uses, both listed above:
the rootfs download (`linux_env.dart`) and `apk add` inside Linux.

## Verdict

**PASS with a precise scope**: after the one-time online setup (Linux, and the tools you want),
lessons, labs, the Linux environment, the coach, progress and the receipt all work with no
network. "Offline" in the README means exactly this; installing new tools needs the internet.
