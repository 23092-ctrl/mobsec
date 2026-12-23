# MOBSEC Hybrid AI Tutor — Batch 11.2 Completion Report

## 1. Initial repository state
- Branch: `feature/mobsec-evolution`
- HEAD (unchanged): `26e8373` — `Adaptive build report (Batch 11): real SSH host tests, emulator end-to-end, limitations`
- Working tree was already dirty/untracked before this batch; pre-existing items preserved untouched: `.gitignore`, `core/slm-runtime/src/trainer.rs`, `slm/train.py`, `core/slm-runtime/examples/accept_check.rs`, `core/slm-runtime/examples/explain_one.rs`, `slm/colab_explain.ipynb`, `slm/explain/*`, `reports/MOBSEC_HYBRID_AI_BYOK_BATCH11.md`, `reports/MOBSEC_HYBRID_AI_BYOK_BATCH11_1.md`.
- Batch 11.1 baseline and partial hybrid work were present (ai_tutor package, gateway, coach/UI wiring started, `AiTutorMode` added).

## 2. Architecture discovered
- Offline tutor remains default/local: `CoachService` -> `FfiLocalTutorEngine` (`mobsec_ffi`/MOBSEC-SLM) via `Isolate.run`; lesson/context built locally (`TrainerContext`, `LessonIndex`, `TrainerMemory`).
- Online path (explicit user action only): `CoachService.askOnline()` / `askOnlineExplanation()` -> consent gate in UI -> `OnlineTutorEngine` -> `AiProviderRouter` -> adapter (`HostedGatewayAdapter` or `OpenAiCompatibleAdapter`) -> `AiHttpClient` (`DartIoAiHttpClient`, redirects disabled).
- Centralized guards: `OnlineTutorPolicy` (mode/config/key/consent/challenge/question/kind gates), `TutorPayloadBuilder` (bounded lesson-only payload, redaction/blocking), `TutorResponseValidator` (strict JSON/refs/flag/lexical checks), `AiTutorSettingsStore` (mode/endpoint/model/hosted-endpoint consent fingerprint).
- Gateway (reference, Node, no paid infra): validates bounded tutor payload, rejects flags/unexpected fields/oversized/rate-limited/missing auth, forwards only normalized prompt to configured OpenAI-compatible upstream, returns normalized answer or safe errors (503 when not configured).

## 3. Files created and modified
### Modified (Batch 11.2)
- `app/lib/mobsec/ai_tutor/models.dart` (mode enum already present; used by refactor)
- `app/lib/mobsec/ai_tutor/settings_store.dart`
- `app/lib/mobsec/ai_tutor/provider.dart`
- `app/lib/mobsec/ai_tutor/engine.dart`
- `app/lib/mobsec/ai_tutor/eligibility.dart`
- `app/lib/mobsec/coach_service.dart`
- `app/lib/mobsec/ui.dart`
- `app/lib/ui/ai_tutor_settings_screen.dart`
- `app/test/mobsec_ai_tutor_test.dart`
- `app/test/mobsec_ai_tutor_ui_test.dart` (format only; existing behavior preserved)

### Created
- `gateway/README.md`
- `reports/MOBSEC_HYBRID_AI_BYOK_BATCH11_2.md` (this report)

### Pre-existing uncommitted/created files preserved (not authored as new feature in this step)
- `app/lib/mobsec/ai_tutor/*` (existing Batch 11.1/hybrid files), `gateway/src/*`, `gateway/test/*`, `gateway/package.json`, prior Batch 11 reports, SLM v2 research files, unrelated dirty files listed above.

## 4. Four-mode implementation details
- **Automatic (`AiTutorMode.automatic`, default mode value):** enabled+consent+eligibility required; uses Hosted only when a hosted gateway URL is configured (`activeProvider=hosted`). If hosted is not configured/unavailable, engine returns config/network/server failure and Coach keeps local answer and shows fallback/unavailable message; it does **not** implicitly route to BYOK. No fake hosted success.
- **Hosted (`hosted`):** uses `HostedGatewayAdapter` -> configured `MOBSEC_AI_GATEWAY_URL`/settings hosted endpoint (`/v1/tutor`). No BYOK key required. Consent required. 503 not-configured mapped to config error ("not available/not configured"), not success.
- **BYOK (`byok`):** uses `OpenAiCompatibleAdapter` with user endpoint/model/key. Requires HTTPS endpoint (no query/fragment/userinfo), model, and secure-storage key before enable/save; key sent only in `Authorization` header to configured provider; no redirects. Key stored via `SecureAiCredentialStore` (`flutter_secure_storage`), not SharedPreferences.
- **Offline (`offline`):** no provider selected (`activeProvider=none`), engine blocks online requests before HTTP client; Coach/local SLM path unchanged. Works without internet/keys/consent.

## 5. Gateway implementation details
- Endpoints: `GET /healthz` (configured/reason, no secrets), `POST /v1/tutor`.
- Auth: `Authorization: Bearer <MOBSEC_AI_GATEWAY_TOKEN>` required.
- Validation: JSON object only; allowed fields `question, lang, task, excerpts`; bounded lengths/counts; lesson-excerpt IDs only; rejects flag/protected markers/unexpected fields; explain task requires exactly one excerpt.
- Protection: no challenge/lab/file/credential fields accepted; response validator rejects flags/unknown refs/forbidden text.
- Reliability/limits: max body, per-IP rate limit, request timeout, upstream fetch `redirect: error`, normalized error statuses (`401/400/413/429/503/502/504`).
- Unconfigured provider/upstream/model/key => `503` stable error (e.g. `upstream_not_configured`), no fake response.
- No secrets logged/returned.

## 6. Consent and security enforcement
- Central path: UI explicit button -> consent dialog (if needed) -> `AiTutorSettingsStore.grantConsent()` fingerprint -> Coach builds bounded payload -> `OnlineTutorPolicy` + engine eligibility -> adapter HTTP request.
- Consent fingerprint: `providerLabel|mode|endpoint|model` (hosted uses hosted endpoint + `hosted` model marker; BYOK uses BYOK endpoint/model). Cleared on mode/endpoint/model/hosted endpoint/enabled change and on key replacement/deletion/revoke action.
- Revoke consent button added in AI tutor settings; offline remains usable.
- Hosted/BYOK both pass same policy/payload/validator gates; automatic only uses eligible configured hosted path and falls back locally on failure.

## 7. Protected-data verification
- `TutorPayloadBuilder` sends only question + selected lesson excerpts; redacts/blocks secrets/flags/env/private-key/jwt markers; `includePasted` default off and bounded.
- `OnlineTutorPolicy` blocks active unsolved/concealed/unguided challenges and unsafe/protected questions.
- `OnlineTutorEngine` zero-request behavior covered by tests for protected challenge contexts/questions; hosted/BYOK/offline routing tests assert no request / no key / correct destination.
- Gateway rejects unexpected fields, flags, oversized payloads, missing auth, rate limit; returns 503 when unconfigured.
- No real flags/secrets/keys used in tests. No API keys logged by code changes.

## 8. Coach and UI integration
- AI tutor settings screen: 4 modes (Automatic/Hosted/BYOK/Offline), descriptions, hosted status text (not configured / invalid URL / configured-check-on-request), BYOK endpoint/model/key fields, save/delete key, pasted-text toggle, consent copy, revoke-consent.
- Coach status line: distinguishes hosted vs BYOK explicit-online availability; offline/local default otherwise.
- Consent dialog: hosted states "configured MOBSEC hosted AI gateway" and "No personal API key is sent"; BYOK states configured endpoint and key only in Authorization header. Explicit request only.
- Online answer/explanation messages keep local answer visible; errors/fallback produce system messages and do not fabricate provider success. Provider labels include `hosted`/`byok`.

## 9. Flutter test results
- Targeted (with `LD_LIBRARY_PATH=/home/cheikh/projects/mobsec/core/target/release`): `flutter test test/mobsec_ai_tutor_test.dart test/mobsec_ai_tutor_ui_test.dart` => **33 passed, 0 failed**.
- Full (same LD_LIBRARY_PATH): `flutter test` => **268 passed, 12 skipped, 0 failed**.

## 10. Gateway test results
- `node --test gateway/test/gateway.test.js` => **7 passed, 0 failed**.
- Existing tests retained: health, missing auth, flags/unexpected fields rejected, rate limit, normalized safe answer/no upstream key leak, unsafe model output rejected, unconfigured hosted mode unavailable.

## 11. Flutter analysis results
- `flutter analyze lib test/mobsec_ai_tutor_test.dart test/mobsec_ai_tutor_ui_test.dart` => **No issues found**.
- Note: deprecated RadioListTile usage replaced with tappable ListTile/icon rows for current Flutter 3.44.2 compatibility.

## 12. Debug APK build result and output location
- `flutter build apk --debug --target-platform android-arm64` => **Success**.
- Output: `app/build/app/outputs/flutter-apk/app-debug.apk`
- For emulator smoke install (x86_64 AVD), also built: `flutter build apk --debug --target-platform android-x64` => Success (same output path overwritten by last build).

## 13. Android emulator verification results
- Emulator/AVD: `emulator-5554`, `sdk_gphone64_x86_64`, Android SDK 34, `sys.boot_completed=1` (already running; did not use obsolete `/opt/android-sdk/tools/emulator`).
- Installed debug x64 APK (`dev.mobsec.app`) and launched `dev.mobcode.mobcode.MainActivity` via `adb shell am start`; process observed (`pidof` returned PID), logcat showed `Displayed dev.mobsec.app/dev.mobcode.mobcode.MainActivity` and no fatal exception.
- Screenshot captured: `/tmp/mobsec_batch11_2.png`.
- Limitation: no full manual UI walkthrough of all four modes on-device (no automated instrumentation for this flow); emulator smoke confirms app launches after refactor.

## 14. Remaining limitations
- No real hosted model/gateway deployment; hosted availability is only safely reported/config-gated, not live-proven.
- No real BYOK provider call (no API key) and no live hosted end-to-end call.
- Automatic mode falls back to local only on explicit request failure/unconfigured hosted (it does not background-probe network); this avoids hidden connectivity checks but means fallback messaging appears after an explicit online attempt.
- Gateway auth is simple bearer token suitable for reference only; no production IAM/quotas/billing/abuse monitoring.
- Full Cargo workspace still has unrelated pre-existing `mobcode-core` test fixture failure (`core/plugins` path missing) — not modified.
- Emulator verification was smoke-level (launch/display/screenshot), not full mode-interaction walkthrough.

## 15. Hosted infrastructure prerequisites
- Deploy `gateway/` behind HTTPS with managed secrets.
- Configure gateway token and upstream provider credentials/model.
- Provision rate limiting/monitoring/log redaction at infra level.
- Build app with `MOBSEC_AI_GATEWAY_URL=https://<gateway-host>` (dart-define) or set hosted endpoint in settings if exposed by product decision.
- Run real end-to-end consent + hosted response + failure/fallback tests on device.

## 16. Exact environment variables required
### Gateway
- `MOBSEC_AI_GATEWAY_HOST` (default `127.0.0.1`)
- `MOBSEC_AI_GATEWAY_PORT` (default `8787`)
- `MOBSEC_AI_GATEWAY_TOKEN` (required)
- `MOBSEC_AI_PROVIDER` (`openai-compatible`)
- `MOBSEC_AI_UPSTREAM_BASE_URL` (https, required for real inference)
- `MOBSEC_AI_UPSTREAM_API_KEY` (required for real inference)
- `MOBSEC_AI_MODEL` (required for real inference)
- Optional limits: `MOBSEC_AI_MAX_BODY_BYTES`, `MOBSEC_AI_MAX_QUESTION_CHARS`, `MOBSEC_AI_MAX_EXCERPT_CHARS`, `MOBSEC_AI_MAX_EXCERPTS`, `MOBSEC_AI_MAX_TEXT_CHARS`, `MOBSEC_AI_RATE_LIMIT_WINDOW_MS`, `MOBSEC_AI_RATE_LIMIT_MAX`, `MOBSEC_AI_REQUEST_TIMEOUT_MS`

### App build-time
- `MOBSEC_AI_GATEWAY_URL` (optional dart-define; empty default means hosted not configured)

## 17. Git branch
- `feature/mobsec-evolution`

## 18. Final commit hash
- `26e8373140350a32a014dc4d77241920028303db` (unchanged; no commit created)

## 19. Final Git working-tree status
- Dirty/untracked work present (includes pre-existing unrelated items and Batch 11/11.2 implementation files). No files staged. No commit/push performed.
- See `git status --short` in working tree for exact current list.
