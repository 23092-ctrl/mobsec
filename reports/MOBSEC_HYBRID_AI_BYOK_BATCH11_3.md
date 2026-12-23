# MOBSEC Hybrid AI BYOK — Batch 11.3 (Fast-track Submission Readiness)

## 1. Repository state
- Branch: `feature/mobsec-evolution`
- HEAD (unchanged): `26e8373` (`26e8373140350a32a014dc4d77241920028303db`)
- Working tree: dirty/pre-existing changes preserved; no commit/push/merge/release/reset/stash.
- Preserved unrelated/pre-existing files (not modified by this batch): `.gitignore`, `app/lib/mobsec/coach_presentation.dart`, `app/lib/ui/settings_screen.dart`, `core/slm-runtime/src/trainer.rs`, `slm/train.py`, `core/slm-runtime/examples/accept_check.rs`, `core/slm-runtime/examples/explain_one.rs`, `slm/colab_explain.ipynb`, `slm/explain/*`.
- Pre-existing modified tracked files also present from prior batches: `app/lib/mobsec/coach_service.dart`, `app/lib/mobsec/ui.dart` (not reverted).

## 2. Implemented validation work (Batch 11.3)
- Fixed real Hosted gateway-auth gap (minimal, production-safe): `HostedGatewayAdapter` now sends `Authorization: Bearer <token>` only when a non-empty gateway token is configured.
  - `app/lib/mobsec/ai_tutor/settings_store.dart`: added `AiTutorSettings.defaultHostedToken = String.fromEnvironment('MOBSEC_AI_GATEWAY_TOKEN', defaultValue: '')` (default empty).
  - `app/lib/mobsec/ai_tutor/provider.dart`: `HostedGatewayAdapter({this.gatewayToken = AiTutorSettings.defaultHostedToken})`; adds Authorization header only when token is non-empty.
  - No hardcoded secret; default remains safe/empty.
- Test-only TLS trust injection (production default unchanged): `app/lib/mobsec/ai_tutor/http_client.dart` `DartIoAiHttpClient({SecurityContext? context})`.
- Added local HTTPS integration stack (untracked, synthetic-only):
  - `gateway/test/integration/generate_certs.sh` — temp local CA/server cert (SAN `IP:127.0.0.1,DNS:localhost`).
  - `gateway/test/integration/mock_provider.mjs` — HTTPS OpenAI-compatible mock provider (`/healthz`, `/_control`, `/v1/chat/completions`), JSONL capture, modes `ok|timeout|401|403|429|500|malformed|flag_output`.
  - `gateway/test/integration/local_stack.mjs` — starts 2 mock providers + configured real gateway handler + unconfigured gateway (503) over HTTPS; emits manifest.
- Added integration test: `app/test/mobsec_hybrid_integration_test.dart` (32 tests) exercising real app adapters/engine/policy/payload/HTTP client over local HTTPS.

## 3. Hosted HTTP integration results (local mock provider)
Verified by actual HTTP requests/responses (Dart `DartIoAiHttpClient` -> real gateway handler -> mock upstream):
- PASS: complete flow (consent, auth, policy, payload, gateway, mock provider, normalized answer) returns bounded answer + lesson ref.
- PASS: Hosted does not require a BYOK key (zero BYOK-provider calls).
- PASS: gateway auth failure (wrong token) -> `auth` failure; no upstream call.
- PASS: gateway unavailable -> `network` failure.
- PASS: gateway 503/unconfigured provider -> `config` failure.
- PASS: gateway reachability alone is not model-operational proof (`/healthz` reachable but configured=false case handled; request fails with config).
- PASS: provider timeout -> gateway 504 -> `timeout`.
- PASS: provider 429 -> `rateLimit`.
- PASS: malformed provider response -> gateway 502 -> `server`.
- PASS: forbidden/unsafe model output -> gateway rejects.
- PASS: invalid gateway response shape -> `response` failure.
- PASS: oversized request rejected before network by centralized policy.

## 4. BYOK HTTP integration results (synthetic key, local mock provider)
- PASS: synthetic credential flow through actual BYOK adapter (`/v1/chat/completions`, Bearer synthetic key) returns normalized answer.
- PASS: missing/empty key blocks before any request (`config`, 0 calls).
- PASS: invalid synthetic credentials -> 401/403 mapped to `auth`.
- PASS: provider 429/500/timeout/malformed mapped to `rateLimit`/`server`/`timeout`/`response`.
- PASS: key replacement and removal work; no outbound request after removal.

## 5. Automatic fallback results
- PASS: available+consented routes through Hosted, never BYOK; source attribution Hosted.
- PASS: not configured / gateway unavailable / model unavailable -> local fallback, single attempt, no BYOK, no duplicate call.
- PASS: missing/revoked consent -> zero requests.

## 6. Offline network-isolation results
- PASS: ask/explain across scenarios generate zero outbound HTTP requests (blocking instrumented client).
- PASS: settings reload and consent changes do not emit AI requests.
- PASS: Offline uses local path only; no Gateway contact/remote availability check in engine path.

## 7. Security canary test results (synthetic only)
Synthetic canaries used only in tests/log captures: `MOBSEC_FLAG_CANARY_7F21`, `MOBSEC_SECRET_CANARY_9B42`, `MOBSEC_ANSWER_CANARY_3D18`, `MOBSEC_PRIVATE_KEY_CANARY_5A66`, `MOBSEC_WORKSPACE_CANARY_2C81`.
- PASS: outbound Hosted/BYOK/Automatic captured HTTP payloads contain no canaries (gateway/provider JSONL inspected).
- PASS: protected challenge context and flag-shaped question are blocked before network (zero requests); flag-shaped question rejected by payload builder.
- PASS: direct injection of protected fields (`flag/secret/lab/hidden_answer/api_key`) into gateway rejected (400), no upstream call.

## 8. Consent and credential security results
- PASS: consent fail-closed without consent across Hosted/BYOK/Automatic (zero requests).
- PASS: changing relevant privacy settings invalidates consent fingerprint (endpoint/model/mode changes).
- PASS: synthetic BYOK key stays in Authorization header only; not in payload bodies, not in SharedPreferences, not in settings JSON.
- PASS: centralized payload protection active in online modes (`TutorPayloadBuilder` + `OnlineTutorPolicy` + engine gates).
- PASS: BYOK cannot bypass policy (same payload/consent/challenge/question gates before adapter call).

## 9. Android verification results (emulator smoke)
- Device: `emulator-5554` (`sdk_gphone64_x86_64`, Android 34). ADB: `/home/cheikh/Android/platform-tools/adb`.
- Emulator already running; did not use obsolete `/opt/android-sdk/tools/emulator`.
- PASS (smoke): debug APK installed (`adb install -r`) and launched (`dev.mobsec.app/dev.mobcode.mobcode.MainActivity` resumed; `dumpsys activity activities` confirms top resumed activity).
- PASS (smoke): screenshot captured outside Git: `/tmp/mobsec_b113_01.png`.
- NOT FULLY AUTOMATED: UI walkthrough of all four mode selections, Hosted status text, BYOK key entry, Offline conversation reply, and persistence-after-restart. Reason: Flutter UI exposes no uiautomator text nodes for reliable tap automation in this session; emulator-to-host mock HTTPS would also require `adb reverse`/`10.0.2.2` + local CA trust (no TLS bypass). These are smoke/manual verification items, not claimed as fully automated.

## 10. Flutter and Gateway test results
- New integration test: `app/test/mobsec_hybrid_integration_test.dart` — **32 passed, 0 failed**.
- Complete Flutter suite: **300 passed, 12 skipped, 0 failed** (with `LD_LIBRARY_PATH=/home/cheikh/projects/mobsec/core/target/release`).
- Gateway tests: `node --test gateway/test/gateway.test.js` — **7 passed, 0 failed**.
- Baseline comparison (Batch 11.2): 268 passed/12 skipped Flutter, 33 targeted AI Tutor, 7/7 Gateway. Current run includes Batch 11.3 integration additions and remains green.

## 11. Flutter analysis results
- `flutter analyze`: **7 issues found** (all pre-existing infos; no error/warning introduced by Batch 11.3 files after cleanup). Remaining infos: curly-braces style in `eligibility.dart`, `provider.dart`, `ui.dart`, `ai_tutor_settings_screen.dart`, and unnecessary `dart:async` import in pre-existing `test/static_server_test.dart`.

## 12. APK output path and SHA-256
- Path: `app/build/app/outputs/flutter-apk/app-debug.apk`
- SHA-256: `713e1b79503b1e594bc9a432d86f83be4f840c06752733bdfc11d0dad2b24681`
- Size: 115M (debug, android-x64)
- Built after Batch 11.3 code changes.

## 13. Known limitations
- No real Hosted infrastructure / real BYOK credentials / real external model calls. Mock-provider results prove local HTTP integration only, not production model quality/availability.
- Android UI mode-walkthrough/persistence not fully automated (smoke launch+screenshot only).
- Local mock stack binds `127.0.0.1`; emulator access would need `adb reverse` or `10.0.2.2` and trusted local CA.
- Known unrelated Cargo fixture failure remains: `plugin::catalog_tests::bundled_catalog_is_valid` (`mobcode-core/src/plugin.rs:487:34`, missing `core/plugins`); not caused by this batch, not fixed.
- `flutter analyze` still reports 7 pre-existing info-level issues.

## 14. Remaining production infrastructure requirements
- Deploy/configure real Hosted gateway endpoint (HTTPS) with `MOBSEC_AI_GATEWAY_TOKEN` and upstream model credentials server-side.
- Provide real provider/model SLA, monitoring, rate limits, and abuse controls.
- Run real Hosted/BYOK smoke against production-grade endpoints (without exposing secrets).
- Complete manual Android UI walkthrough on device/emulator for all 4 modes and persistence.

## 15. Git branch, HEAD, and working-tree status
- Branch: `feature/mobsec-evolution`
- HEAD: `26e8373`
- Status: dirty/untracked changes present (pre-existing + Batch 11/11.1/11.2/11.3 work). No commit/push/merge/release performed.

## Evidence (commands actually run)
- `node --test gateway/test/gateway.test.js` => 7/7 pass.
- `flutter test test/mobsec_hybrid_integration_test.dart` (with LD_LIBRARY_PATH) => 32/32 pass.
- `flutter test` (full, with LD_LIBRARY_PATH) => 300 passed, 12 skipped.
- `flutter analyze` => 7 info issues (pre-existing).
- `git diff --check` => clean.
- `flutter build apk --debug --target-platform android-x64` => success.
- `adb devices` => `emulator-5554 device`; `adb install -r` => Success; `dumpsys activity activities` => MainActivity resumed.
- `cargo test --workspace` (core) => 27 passed, 1 failed (known unrelated `bundled_catalog_is_valid` missing `core/plugins`).
- Local mock perf probe (mock-only): payload build ~126ms; hosted request ~88ms; BYOK ~17ms; 5 hosted requests avg ~10.2ms.
