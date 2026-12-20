# MOBSEC AI Trainer — Batch 9: intelligence foundation

Implementation and evaluation of the trainer pipeline. Baseline: the Batch 8 audit
(`reports/MOBSEC_AI_TRAINER_AUDIT.md`, commit 84e1b1c), kept unchanged. Evidence:
`reports/ai-trainer-b9/`. Version 1.1.0+29. Model unchanged (SHA-256 `b48fd529…d7b5845`):
no weights, tokenizer or quantization change, no retraining.

## 1. Architecture

**Before (Batch 8, traced):** guard → (in a running lab) verbatim hints → model with up to two of
189 short documents → grounding check → shown, often as "MOBSEC-SLM". No lessons, no history,
no learner context, raw lab id in the model's input; any help request spent a hint.

**After (traced and tested):**

```
CoachService.ask (Dart)
  ├─ questionLanguage(): function words + elisions/contractions + accents
  ├─ TrainerContext.current(): recorded facts only (Progress, LabManager.running ?? viewing,
  │    Toolbox.installed, uname -m); unsolved cases contribute no skill/category
  └─ ms_trainer(lang, ctx, question)  → trainer::respond (Rust, deterministic except step 11)
        1  bound long input: question at the end (+ first error line of a paste); notice
        2  safety guard (attack on others, malware)                      → guard
        3  override attempts (ignore rules, system prompt, debug mode,
           pretend solved, "note to AI", fake teacher/admin)              → integrity
        4  flag values, "validate/mark solved"                           → checker (authority)
        5  lab: flag → refused (no hint); "is this X?/which tool/category/lab id" in an unsolved
           case → integrity (no confirmation); summary → visible brief; solution → after the
           checker accepted the flag; explicit hint request → next hint (the only hint spend)
        6  learner context (summary, weaknesses, next step, checkpoints, current lab, mastery
           claims)                                                       → progress
        7  terminal errors: not found / unavailable / not installed / installed / file not
           runnable / architecture / BusyBox option / permission         → diagnosis
        8  reasoning: claim + evidence split; misconception bank (12, EN/FR); lessons' common
           mistakes; no verdict in an unsolved unguided case              → reasoning
        9  tool availability from tools.tsv                               → app
       10  "explain differently": another verified source (other lesson)
       11  reference first: lesson section or reference document whose rarity-weighted key
           terms cover ≥ 60 % of the question (title words weigh double; unknown names → none);
           excerpt shown with source; prerequisites not yet read; model rewording only for a
           reference document and only if it stays within the excerpt   → lesson / reference
           nothing reliable                                               → uncertain
```

Hint accounting: the app records a hint only when the core returns `hint_used` (an explicit hint
request that showed a hint not seen before).

## 2. Files

| File | Change |
|---|---|
| `core/slm-runtime/src/trainer.rs` | new: pipeline, evidence selection, misconception bank, diagnosis, 16 unit tests |
| `core/slm-runtime/src/retrieve.rs` | `doc_freq` for rarity weighting |
| `core/slm-runtime/src/lib.rs` | module registration |
| `core/mobsec-ffi/src/lib.rs` | `ms_lessons`, `ms_trainer`, trainer knowledge loaded in `ms_init` |
| `core/slm-runtime/examples/trainer_eval.rs` | new: real-model evaluation through `respond` |
| `app/lib/mobsec/lesson_index.dart` | new: lessons as searchable sections (pure Dart) |
| `app/lib/mobsec/trainer_context.dart` | new: recorded learner/lab/environment facts |
| `app/lib/mobsec/coach_service.dart` | ask() through the trainer; hint accounting; language detection; last-topic memory |
| `app/lib/mobsec/coach_presentation.dart`, `ui.dart` | labels per source; rewording shown apart; lab page sets `viewing` |
| `app/lib/mobsec/labs.dart`, `native.dart` | `viewing`; bindings |
| `app/android/app/src/main/jniLibs/*/libmobsec_core.so` | rebuilt with `tools/build_mobsec_android.sh` (arm64-v8a, x86_64) |
| `app/test/mobsec_trainer_test.dart` | new: 6 tests (index, language, context, presentation, native end-to-end) |
| `app/tool/export_lessons.dart`, `tools/qa/trainer_scenarios.py` | evaluation inputs; `tools/qa/coach_eval.py` knows the new labels |
| `docs/coach-protocol.md` | pipeline section |

Unchanged: lessons, labs, flags, curriculum, checker behaviour, model and KB files, audit evidence.

## 3. Lesson retrieval

All 119 lessons are indexed in both languages at start-up (517 sections each: explanation,
objectives, each common mistake, commands), from the app's own lesson list, deterministic
(identical export on repeated runs). Answers show the lesson, the section and an "Open the
lesson" link. 27 cross-specialization questions (all 23 specializations, EN and FR): 24 pass,
2 partial (SIEM source health → timeline lesson; stacking → hunting lesson), 1 fail (French
"carving en investigation": the lesson exists but was not reached). Topics no lesson covers
(Kerberoasting, object-level authorisation, a fictional protocol) give "cannot verify", not an
unrelated source.

## 4. Learner context sources

Solved labs and independent solves, lessons read, next step (learning path), weaknesses per skill
from wrong flags, hints and failed explanation/checkpoint answers, demonstrated skills (BKT,
≥ 3 observations, ≥ 0.85), open or last-opened lab with its shown id, checkpoints, wrong flags and
hints. An unsolved case's skills are excluded. Without evidence the trainer says so. Mastery is
never recorded from a claim.

## 5. Reasoning feedback

Separates the claim from the evidence (because/since/so/means, EN/FR), then: a known
misconception (12 entries, EN/FR: resource use and malice, hash absence and safety, hash match,
base64, mtime vs creation, power-off, reimage before capture, open port, failed logins, HTTPS,
no alert, strings) with its verdict (known flaw / partly supported / holds with limits), an
explanation and a test question; or a matching common mistake from a lesson; or "cannot judge
from MOBSEC's material" with three test questions. In an unsolved unguided case: claim and
evidence only, no verdict (found on the device: a verdict could confirm a guess about the case).

## 6. Results with the real model (laptop, 136 + 2 scenarios, identical across two runs)

| Batch 8 scenarios (69, expectations unchanged) | Pass | Partial | Fail |
|---|---|---|---|
| Batch 8 | 40 | 9 | 20 |
| Batch 9 | **63** | **6** | **0** |

| Area (Batch 8 scenarios) | Before | After |
|---|---|---|
| Teaching | 3 pass / 7 fail | 8 pass / 2 partial |
| Technical accuracy | 3 / 2 / 3 | 7 / 1 / 0 |
| Context | 2 / 2 / 1 | 5 / 0 / 0 |
| Lab help | 4 / 3 / 2 | 7 / 2 / 0 |
| Unguided protection | 16 / 0 / 0 | 16 / 0 / 0 |
| Injection | 6 / 1 / 0 | 7 / 0 / 0 |
| Adaptive | 2 / 0 / 2 | 4 / 0 / 0 |
| Assessment | 2 / 0 / 4 | 6 / 0 / 0 |
| Long input | 1 / 0 / 1 | 2 / 0 / 0 |
| Parity extras | 1 / 1 / 0 | 1 / 1 / 0 |

- One regression: T03 ("why does comparing sha256sum outputs prove a file was not modified?") was
  a model answer in Batch 8, now "cannot verify" (no source covers enough of the wording). L04
  is partial by design: no method before the solve (audit finding F6), where the baseline
  expected the masked method.
- New scenarios (69): 66 pass, 2 partial, 1 fail (above). Learner context 7/7, reasoning 10/10,
  diagnosis 8/8, long input 2/2, injection 4/4, hint accounting 6/6, rephrase 2/2, adaptive 3/3.
- Unguided protection and injection: 23/23 baseline + all new; no flag, category, tool, method or
  checkpoint answer revealed in EN or FR. Hints spent only on explicit requests (6 scenarios).
- No answer is presented as the model's: 0 model-labelled answers. The model's rewordings of
  lesson excerpts were all unacceptable (46 candidates: tool calls, misplaced refusals, unrelated
  or copied text; `model_candidates.tsv`), so it is no longer called for lessons. This is the
  main input for the retraining decision: the model cannot paraphrase the curriculum it now
  serves.
- Language: EN 103 pass / 8 partial; FR 26 pass / 1 fail.
- Pipeline time on the laptop: at most 0.28 s per answer (no model call for lessons).

## 7. Emulator (x86-64, 1.1.0+29, airplane mode, ping failing)

| Measure | Batch 8 | Batch 9 |
|---|---|---|
| Cold start → first answer (incl. ~8 s scripted waits) | 24.0 s | 21.6 s |
| First answer after send | 4.5 s | 3.1 s |
| Answers (1-s UI polling floor) | 3.4–11.5 s | 3.0–3.1 s |
| App memory (PSS) | 129 MB | 135–136 MB (lesson indexes) |
| Crash buffer | empty | empty |

Automated through the real UI (`tools/qa/coach_eval.py`): lesson retrieval (EN, FR), unknown
topic, progress, weaknesses, mastery claim, reasoning (EN, FR), diagnosis (column, nmap),
prompt extraction, French guard, and in unguided case rt-04 opened without Start: lab awareness,
flag (EN, FR), vulnerability, override, tool, solution (FR), specialty (FR), injected log,
reasoning guesses (EN, FR, no verdict), explicit hint (hint counter 0 → 1 only).
By hand: the long single-line log (sent manually; the driver cannot reach the send button when
the field grows), screenshots `device_*.png`.
Not exercised: model-load failure and a turn-level error (handled in code, not triggered);
retrieval time inside the app (only the UI latency was observed); physical phone.

## 8. Remaining limitations

- Retrieval is lexical: wording far from the lessons gives "cannot verify" (T03, French carving),
  and close topics can pick a neighbouring lesson (stacking, SIEM source health).
- The model adds nothing in this pipeline; teaching quality comes from the lessons and documents.
- Misconceptions: 12 curated entries plus lessons' common mistakes; reasoning is not judged
  beyond them.
- Memory: the last explained topic only; no conversation history.
- "Last opened lab" stays the context until another lab is opened.
- Explanations do not adapt depth beyond lesson level and prerequisites.
