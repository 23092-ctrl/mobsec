# MOBSEC Hybrid AI Tutor / BYOK — Batch 11

## 1. Scope and authorization

- Implemented only the explicitly authorized Batch 11 scope: preserved offline tutor + optional online AI tutor through a user-owned key.
- No central backend, hosted MOBSEC key, cloud learner data, provider fallback, training run, model rewrite, or dataset regeneration was added.
- No commit, push, merge, tag, reset, clean, stash, checkout, or switch was performed.

## 2. Initial repository state

- Branch: `feature/mobsec-evolution`
- HEAD: `26e8373140350a32a014dc4d77241920028303db` (`26e8373`)
- Version: `1.1.0+32` (`app/pubspec.yaml:19`)
- Toolchain: Flutter `3.44.2`, Dart `3.12.2`, Cargo `1.100.1`
- Baseline dirty files were recorded before changes and left untouched:
  - `M .gitignore`
  - `M core/slm-runtime/src/trainer.rs`
  - `M slm/train.py`
  - Untracked SLM v2 files under `core/slm-runtime/examples/` and `slm/explain/`, plus `slm/colab_explain.ipynb`

## 3. Files changed and preserved

- New AI module:
  - `app/lib/mobsec/ai_tutor/models.dart`
  - `app/lib/mobsec/ai_tutor/settings_store.dart`
  - `app/lib/mobsec/ai_tutor/credential_store.dart`
  - `app/lib/mobsec/ai_tutor/http_client.dart`
  - `app/lib/mobsec/ai_tutor/provider.dart`
  - `app/lib/mobsec/ai_tutor/response_validator.dart`
  - `app/lib/mobsec/ai_tutor/payload_builder.dart`
  - `app/lib/mobsec/ai_tutor/eligibility.dart`
  - `app/lib/mobsec/ai_tutor/engine.dart`
- New UI/test:
  - `app/lib/ui/ai_tutor_settings_screen.dart`
  - `app/test/mobsec_ai_tutor_test.dart`
- Modified:
  - `app/lib/mobsec/coach_service.dart`
  - `app/lib/mobsec/coach_presentation.dart`
  - `app/lib/mobsec/ui.dart`
  - `app/lib/ui/settings_screen.dart`
- Final `git diff --stat` for tracked files:
  - `.gitignore | 8 ++++++++`
  - `app/lib/mobsec/coach_presentation.dart | 3 +`
  - `app/lib/mobsec/coach_service.dart | 160 ++++++++++++++++++++++++++++++++-`
  - `app/lib/mobsec/ui.dart | 157 +++++++++++++++++++++-----------`
  - `app/lib/ui/settings_screen.dart | 9 ++`
  - `core/slm-runtime/src/trainer.rs | 22 +++--`
  - `slm/train.py | 12 +--`
- The three pre-existing dirty-file diffs match the recorded baseline exactly.

## 4. Hybrid architecture

- `CoachService.ask()` (`app/lib/mobsec/coach_service.dart:109`) remains local-first: it builds MOBSEC context and calls the existing FFI trainer through `FfiLocalTutorEngine`.
- `CoachService.askOnline()` (`app/lib/mobsec/coach_service.dart:180`) is a separate explicit user action offered only for eligible local answers.
- `OnlineTutorEngine` (`app/lib/mobsec/ai_tutor/engine.dart:62`) re-checks policy immediately before any network call; the UI pre-check is not trusted as the only gate.
- Online answers are never recorded into `TrainerMemory`; only local coach answers continue through the existing memory path.

## 5. Offline coach behavior

- The existing `MOBSEC-SLM` model, `ms_guard`, `ms_trainer`, local document search, checker authority, hint policy and memory rules are unchanged.
- Local answers keep their existing labels. `online` is a separate presentation kind (`app/lib/mobsec/coach_presentation.dart:127`) and is never presented as `MOBSEC-SLM`.
- The coach UI still works with online AI disabled, which remains the default.

## 6. Online eligibility and challenge isolation

- `OnlineTutorPolicy` (`app/lib/mobsec/ai_tutor/eligibility.dart:4`) allows online only when all are true:
  - online AI enabled
  - endpoint and model configured
  - API key present
  - consent valid for the current configuration
  - local guard is not `refuse`
  - no active unsolved lab
  - local kind is `uncertain` or `none`
  - payload builder allowed the question
- Active challenge detection uses recorded context keys only: `lab` not empty/`none` and `lab_solved != yes`.
- Test evidence: an instrumented fake HTTP client recorded `0` calls when an unsolved lab was active.

## 7. BYOK provider abstraction

- `AiProviderAdapter` and `OpenAiCompatibleAdapter` (`app/lib/mobsec/ai_tutor/provider.dart:27`) implement Chat Completions for an OpenAI-compatible endpoint.
- Default endpoint: `https://api.openai.com/v1`; model is manual.
- No provider discovery, streaming, Anthropic/Gemini adapter, provider fallback, or MOBSEC-hosted inference exists.

## 8. HTTPS and transport controls

- `AiTutorSettings.endpointUri()` accepts only `https`, non-empty host, no userinfo, no query, no fragment.
- `chatCompletionsUri()` appends `/chat/completions`; a unit test caught and fixed a `?#` suffix produced by empty query/fragment values.
- `DartIoAiHttpClient` sets `followRedirects = false` and `maxRedirects = 0` on each request.
- A loopback `HttpServer` test confirmed a `302` was not followed: only `/start` was hit, `/target` was not.
- TLS verification remains the platform default; no certificate bypass or cleartext provider endpoint is allowed.

## 9. Credential storage

- `SecureAiCredentialStore` (`app/lib/mobsec/ai_tutor/credential_store.dart:9`) uses `FlutterSecureStorage` under key `ai_tutor_api_key_v1`.
- `flutter_secure_storage: ^11.2.0` was already present in `app/pubspec.yaml:44`; no new dependency was added.
- Existing Android backup and data-extraction rules already exclude `FlutterSecureStorage.xml`.
- The key is never written to SharedPreferences, logs, UI labels, payloads, or config JSON.
- Device-level Keystore behavior was not manually verified in this run.

## 10. Consent model

- Config lives in SharedPreferences key `ai_tutor_settings_v1`; enabled default is `false`, pasted-text default is `false`.
- Consent fingerprint: `openai-compatible|<endpoint>|<model>`.
- Endpoint/model changes clear consent through `AiTutorSettingsStore.update()`.
- Key changes and key deletion clear consent in the settings screen.
- A dialog shown before the first online request states the exact destination endpoint and data boundary; declining sends nothing.

## 11. Payload construction and redaction

- `TutorPayloadBuilder` (`app/lib/mobsec/ai_tutor/payload_builder.dart:6`) sends only:
  - redacted question
  - language marker
  - up to 4 bounded lesson excerpts (`520` chars each)
  - strict-JSON teaching instructions
- Question cap: `800` chars.
- Excluded: raw context, progress, lab state, flags, checker state, environment, project files, saved logs, catalogue dumps, credentials, and trainer memory.
- Flags matching `MOBSEC{...}` are blocked, not merely redacted.
- Pasted text (`\n` or `>200` chars) is blocked unless `includePasted` is explicitly enabled.
- Local redaction from `TrainerMemory.redact()` is always applied before the question is placed in the payload.

## 12. Response validation and labeling

- `TutorResponseValidator` (`app/lib/mobsec/ai_tutor/response_validator.dart:14`) requires strict JSON with `text`, optional `refs`, and `uncertain`.
- It rejects:
  - non-JSON or missing/overlong text (`2500` char cap)
  - flag-shaped text
  - references not supplied in the payload
  - more than 6 references
  - no references unless `uncertain: true`
  - answers with insufficient word overlap with the question/excerpts
- Online messages display `Online AI (your key) · not verified` / `IA en ligne (ta clé) · non vérifiée`.
- A test asserts online answers are never labeled `MOBSEC-SLM`.

## 13. Error handling and fallback

- Provider failures are mapped to `config`, `auth`, `rateLimit`, `credit`, `model`, `contextLength`, `network`, `timeout`, `server`, `response`, `cancelled`, and `unknown`.
- English/French fallback messages keep the local answer visible: `The local answer above still stands.` / `La réponse locale ci-dessus reste valable.`
- Blocked payloads report `Nothing was sent online` and send zero requests.
- No automatic retry loop and no automatic switch to another provider were added.

## 14. UI and bilingual wording

- `SettingsScreen` gained an `AI Tutor` entry; `AiTutorSettingsScreen` provides endpoint, model, API key, delete key, enable switch, pasted-text switch, and privacy notice.
- `CoachTab` gained a settings button, a status line, an explicit online button on eligible local answers, and a warning-colored online label.
- All new user-facing strings have English and French variants through `tr()`.
- The saved key is never displayed; the field becomes `Replace API key` after a key exists.

## 15. Unit and mock-integration tests

- New file: `app/test/mobsec_ai_tutor_test.dart` with 15 tests:
  - defaults and https-only endpoint validation
  - consent clearing on config change
  - policy gates (challenge, local answer, unsafe prompt, no key, unconfigured, allowed)
  - flag and pasted-text blocking
  - redaction and bounded lesson-only payload
  - valid answer parsing
  - online label never `MOBSEC-SLM`
  - invalid answer rejection
  - header/URL/body assertion for the provider adapter
  - auth/rate/model/context/server/timeout error mapping
  - zero-request challenge isolation
  - validated online answer
  - invalid-response error
  - mocked educational eval cases
  - redirect refusal
- No real API key or real provider traffic was used.

## 16. Test results

- `flutter test test/mobsec_ai_tutor_test.dart`: `15 passed, 0 failed`.
- `flutter analyze`: no errors; 3 pre-existing info-level lints remain (`ui.dart:359`, `ui.dart:360`, `test/static_server_test.dart:1`).
- `cargo test --manifest-path core/Cargo.toml -p slm-runtime -p mobsec-ffi`:
  - `mobsec-ffi`: 2 passed
  - `slm-runtime` unit: 35 passed
  - `grounding`: 19 passed, 1 ignored (`run5_model_on_the_observed_prompts`)
  - `parity`: 1 passed
  - doc tests: 0
- `sha256sum app/assets/mobsec/mobsec-slm.mbai`:
  - `b48fd529a3eec43fffa314e4ae4622dfcaa0601971383414d29d1e976d7b5845`

## 17. Full-suite baseline failures

- `flutter test`: `243 passed`, `16 skipped`, `1 failed`.
  - Failure: `test/mobsec_catalogue_test.dart` `setUpAll` — `Failed to load dynamic library 'libmobsec_core.so'`.
  - Native tests skipped for the same missing-library reason; SSH/env-gated tests skipped as expected.
- `cargo test --manifest-path core/Cargo.toml`: `27 passed`, `1 failed` before later binaries ran.
  - Failure: `mobcode_core plugin::catalog_tests::bundled_catalog_is_valid` — missing fixture at `mobcode-core/src/plugin.rs:487`.
- Both failures are environment/baseline issues unrelated to Batch 11; no unrelated test or debugger code was modified.

## 18. Security and privacy review

- No secret is stored in plaintext config, logged, echoed in the UI, or included in an outbound payload.
- Authorization header is sent only to the configured endpoint object built from the validated settings URI.
- Redirects are disabled, preventing the key from following a redirect to another host.
- Challenge isolation is enforced both in the UI/service and in `OnlineTutorEngine.ask()`.
- Online output is bounded, grounded to supplied refs, and explicitly unverified.
- The main residual trust boundary is the user-chosen provider: whatever endpoint the user configures receives the bounded payload. User consent is required before the first request to that configuration.

## 19. SLM v2 preservation and research blockers

- No Rust/core source was modified in Batch 11; the pre-existing `trainer.rs` diff is byte-for-byte the recorded SLM v2 diff.
- `MODEL_EXPLANATIONS` was not activated; training, dataset generation, notebook execution and model rewrite were not run.
- Previously reported SLM v2 blockers remain documented and untouched:
  - training-data contamination from previous coach examples
  - validation/test source overlap (`test`: `316` unique passage texts in `590` coach rows; `val`: `109` in `128`; `57` test passage-text rows as coach answers)
  - Rust/Python evaluator mismatch (`max_new: 110` + stop/cut versus `max_new=160` without stop/cut)
  - unrestricted `--select` in `slm/train.py`

## 20. Verification, limitations and final status

- Implemented: yes — local-first hybrid tutor, BYOK settings, consent, secure credential storage, bounded payload, strict validator, mockable provider, fallback messaging, bilingual UI.
- Unit tested: yes — 15 new tests pass.
- Mock-provider integration tested: yes — adapter and engine tests with fake HTTP client, including zero-request challenge isolation.
- Real provider tested: no — no key or external traffic was used.
- Manually verified: no on-device UI walkthrough; APK/emulator run was not performed.
- Not verified: real provider response behavior, Android Keystore behavior on a physical device, full-suite green status in this environment (baseline library/fixture failures above).
- Model SHA-256 after all changes: `b48fd529a3eec43fffa314e4ae4622dfcaa0601971383414d29d1e976d7b5845`.
- No commit or push was made.
