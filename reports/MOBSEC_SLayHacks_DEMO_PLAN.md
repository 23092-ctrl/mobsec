# MOBSEC — SlayHacks Demo Plan (Batch 11.3 fast-track)

**Goal:** show MOBSEC as an integrated cybersecurity learning + development platform (not a chatbot).  
**Duration target:** 2:30–3:30. Record on emulator/device with a clean install; use real app behavior only.  
**Rule:** do not present mock-provider/local integration tests as real Hosted AI. If Hosted is not configured in the demo environment, say “Hosted mode is architected and validated by local HTTP integration tests; production endpoint not configured in this build.”

## Scene 1 — Introduction (0:00–0:20)
- **Shot:** MOBSEC home/launch screen.
- **Narration (approx.):** “MOBSEC is a mobile cybersecurity learning platform that combines structured training, hands-on labs, an integrated IDE, and an AI tutor that can work offline.”
- **Evidence on screen:** app name/icon, main navigation.

## Scene 2 — Learning Platform (0:20–0:45)
- **Shot:** learning/catalog view showing tracks/specializations and progression.
- **Action:** scroll specialties/stages; open one learning path.
- **Narration:** “MOBSEC organizes cybersecurity learning into structured specializations and stages, covering 23 specializations, 115 learning stages, 103 lessons, and 130 practical labs.”
- **Key message:** structured curriculum, not isolated prompts.

## Scene 3 — Practical Training (0:45–1:10)
- **Shot:** open a real lesson/lab (safe, non-sensitive demo lab).
- **Action:** read objective, show task/check flow, show where learner practices.
- **Narration:** “Learners move from theory to hands-on practice inside the same app, with guided labs and protected challenge validation.”
- **Safety:** do not reveal real flags/solutions; use a solved/demo-safe lab state.

## Scene 4 — Integrated Development Environment (1:10–1:45) — core differentiator
- **Shot:** IDE/editor + terminal/output panel.
- **Action:** open/create a small file or existing exercise, run it through the integrated terminal/execution flow, show output.
- **Narration:** “MOBSEC includes an integrated development environment and terminal workflow, so learners can write, run, and inspect code where they learn.”
- **Key message:** learn + code + execute in one product.

## Scene 5 — Hybrid AI Tutor (1:45–2:30)
- **Shot:** AI Tutor settings and chat.
- **Action (real):**
  1. Open AI Tutor settings; show 4 modes: `Automatic`, `Hosted`, `BYOK`, `Offline`.
  2. Show Hosted status text (configured/not configured as actually shown).
  3. Show BYOK config fields (endpoint/model/key UI) without entering real secrets.
  4. Switch to `Offline` (or `Automatic` with no hosted configured) and ask a lesson-related question; show local tutor response.
  5. Show mode persistence after restart only if pre-verified during recording.
- **Narration:** “The AI tutor supports four modes. Automatic prefers Hosted when configured and consented, falls back to local. BYOK uses the user’s own endpoint/key. Offline keeps tutoring fully on-device with zero external AI requests.”
- **Honesty line:** “Hosted/BYOK HTTP integration was validated locally with mock providers and synthetic credentials; real provider deployment is separate production infrastructure.”

## Scene 6 — Responsible AI & Security (2:30–2:55)
- **Shot:** consent/settings + quick evidence slide or terminal overlay (optional) showing test names/results.
- **Action:** show consent/online-mode control; mention protections.
- **Narration:** “Online tutoring is explicit and consent-gated. Outbound payloads are centrally bounded/redacted to lesson context; challenges, flags, secrets, credentials, and private workspace data are not sent. API keys are stored securely, not in ordinary preferences. Offline mode makes no external AI requests.”
- **Evidence to mention (real):** local HTTP integration tests 32/32 pass; full Flutter 300 pass/12 skipped; gateway 7/7; canary/consent/network-isolation tests pass.

## Scene 7 — Closing (2:55–3:10)
- **Shot:** return to main app view.
- **Narration:** “MOBSEC helps learners study cybersecurity, practice in real labs, write and run code in an integrated IDE, and get AI assistance—with an offline-first path when connectivity or privacy matters.”
- **CTA/text card:** MOBSEC — Learn. Practice. Build. Defend.

## Recording checklist
- Use debug APK built from current tested state (`app/build/app/outputs/flutter-apk/app-debug.apk`, SHA-256 recorded in Batch 11.3 report).
- Close unrelated notifications; airplane mode optional only for Offline segment (do not claim Hosted works).
- Prepare one safe lesson question for Offline tutor.
- No real keys, no real flags, no private challenge material on screen.
- Capture backup screenshots outside Git (`/tmp/`).
