# MOBSEC evolution — test report (1.1.0+18, Dec 19, 2026)

Environment: Arch Linux laptop (i5-1135G7, CPU only); emulator AVD API 34 x86_64 (`-cpu host`).
No physical device was used for this build.

| Area | Result | Status |
|---|---|---|
| Flutter tests | 169 passed, 5 skipped (pre-existing skips) | PASS (laptop) |
| `flutter analyze` | 4 infos, all pre-existing | PASS |
| Rust `slm-runtime` + `mobsec-ffi` | 14 unit + 2 FFI + 1 parity + 20 grounding (incl. the model-running one) | PASS (laptop) |
| Rust `mobcode-core` `bundled_catalog_is_valid` | fails: looks for `core/plugins`, catalogue is at repo root; unchanged since the MobCode import (c0ba6f2) | FAIL, pre-existing, not caused by this work |
| 608-question regression (v9) | see `MOBSEC_AI_EVOLUTION.md`; small cost, no rise in wrong answers | PASS with noted regression |
| 60-question evolution evaluation | improved 0.72 vs baseline 0.29 | PASS (development evaluation) |
| Placement tests | 8/8 | PASS (laptop) |
| Learning-path tests | 18/18 | PASS (laptop) |
| Labs on host | 58/58 | PASS |
| Labs inside the app on the emulator | 58/58 | PASS (emulator) |
| Upgrade install over 1.0.1 data | progress kept, labs installed 50 → 58 | PASS (emulator) |
| Coach tutor/guard through UI | hints 1-3, method masked, flag refused, FR, solution after solve, guard, what-next EN/FR | PASS (emulator) |
| Placement through UI | 13 questions, result saved, path updated | PASS (emulator) |
| Offline (Wi-Fi and data off, ping fails) | app start, lesson → lab, terminal decode, hint, KB answer, flag | PASS (emulator) |
| Persistence after force-stop / kill | solved, hints, placement kept; Home recommendation updated | PASS (emulator) |
| Crash buffer | 0 entries during the session | PASS (emulator) |
| Each of 8 new labs fully through the UI | 3 of 8 | PARTIAL |
| Physical phone, 1.1.0 | — | NOT TESTED |

## Builds
| APK | Size | SHA-256 |
|---|---|---|
| x86_64 (`--target-platform android-x64`) | 20,329,367 B | `ebc0cf573d9bcf3fbe48375a0810b5419e3379da0e4ba83292d9eb39a976d856` |
| arm64 (`--target-platform android-arm64`) | 20,123,873 B | `5bd05d2dac690e82508c86350aabc1bae54028bae991265e302f6edc761f42c8` |

Both: package `dev.mobsec.app`, versionCode 18, versionName 1.1.0; model asset SHA-256
`b48fd529…7b5845`; `libmobsec_core.so` in each APK equals the fresh `tools/build_mobsec_android.sh`
output after NDK `llvm-strip --strip-unneeded` (AGP's packaging strip), and exports `ms_tutor`/`ms_guard`.
Each APK also carries the other ABI's proot/mobsec libraries from `jniLibs` (pre-existing layout, not
stale code; a size cost of a few MB). APKs are local build outputs, not published.

Evidence: `reports/evolution-evidence/` (lab run log and CSV, coach JSONL, network state, screenshots).
