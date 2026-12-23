# MOBSEC AI Gateway (reference)

Minimal reference gateway for MOBSEC Hosted AI mode. It is independently deployable but **not provisioned** by this repo.

## What it does
- `GET /healthz` -> `{ok, configured, reason}` (no secrets).
- `POST /v1/tutor` (auth required) -> validates/redacts bounded tutor payload, forwards to a configured OpenAI-compatible upstream, returns normalized `{text, refs, uncertain, provider, model}`.

## Safety
- Requires `Authorization: Bearer <MOBSEC_AI_GATEWAY_TOKEN>`.
- Accepts only bounded lesson-tutor payload fields (`question`, `lang`, `task`, `excerpts`); rejects flags/unexpected fields/oversized bodies.
- No challenge/lab/file/credential fields are accepted.
- Rate limited per client IP.
- If upstream/provider is not configured, returns `503` with a stable error (no fake AI response).
- Does not log secrets; do not put real keys in source.

## Environment
- `MOBSEC_AI_GATEWAY_HOST` (default `127.0.0.1`)
- `MOBSEC_AI_GATEWAY_PORT` (default `8787`)
- `MOBSEC_AI_GATEWAY_TOKEN` (required)
- `MOBSEC_AI_PROVIDER` (`openai-compatible`, default)
- `MOBSEC_AI_UPSTREAM_BASE_URL` (https base URL, required for real inference)
- `MOBSEC_AI_UPSTREAM_API_KEY` (upstream key, required for real inference)
- `MOBSEC_AI_MODEL` (required for real inference)
- Limits/timeouts: `MOBSEC_AI_MAX_BODY_BYTES`, `MOBSEC_AI_MAX_QUESTION_CHARS`, `MOBSEC_AI_MAX_EXCERPT_CHARS`, `MOBSEC_AI_MAX_EXCERPTS`, `MOBSEC_AI_MAX_TEXT_CHARS`, `MOBSEC_AI_RATE_LIMIT_*`, `MOBSEC_AI_REQUEST_TIMEOUT_MS`

## Run / test
```bash
cd gateway
npm test
MOBSEC_AI_GATEWAY_TOKEN=... MOBSEC_AI_UPSTREAM_BASE_URL=... MOBSEC_AI_UPSTREAM_API_KEY=... MOBSEC_AI_MODEL=... npm start
```

With missing upstream config the gateway stays up but `/v1/tutor` returns `503` (safe not-configured state).

## Local HTTPS for emulator testing
The app only talks to Hosted gateways over verified HTTPS. To test Hosted mode on an emulator without deploying:
```bash
test/integration/generate_certs.sh /tmp/mobsec-tls          # 2-day local test CA + 127.0.0.1 cert
MOBSEC_AI_TLS_DIR=/tmp/mobsec-tls MOBSEC_AI_GATEWAY_TOKEN=... MOBSEC_AI_UPSTREAM_BASE_URL=... \
  MOBSEC_AI_UPSTREAM_API_KEY=... MOBSEC_AI_MODEL=... node tools/https_local.mjs
adb reverse tcp:8443 tcp:8443                               # emulator's 127.0.0.1:8443 -> this PC
```
Install `ca.pem` as a trusted CA on the emulator only (a rooted test image), build the app with
`--dart-define=MOBSEC_AI_GATEWAY_TOKEN=...` and set the Hosted endpoint to `https://127.0.0.1:8443`.
TLS verification stays on; the test CA is never shipped.
