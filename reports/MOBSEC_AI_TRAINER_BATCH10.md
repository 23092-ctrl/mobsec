# MOBSEC AI Trainer — Batch 10: Retrieval, Memory and Reasoning

Branch `feature/mobsec-evolution`, version 1.1.0+30. Evidence: `reports/ai-trainer-b10/`.
Batch 8 (`reports/ai-trainer-audit/`) and Batch 9 (`reports/ai-trainer-b9/`) evidence is unchanged.

## 1. Initial repository state

| Check | Result |
|---|---|
| Branch | `feature/mobsec-evolution`, working tree clean |
| HEAD | `83226c7` (Batch 9 report), after `e11eea2` (Batch 9 implementation) and `84e1b1c` (Batch 8 audit) |
| Version | 1.1.0+29 |
| Model SHA-256 | `b48fd529…7b5845` (expected value) |
| QA branch `qa/1.0.1-lab-lifecycle` | `b35392d`, not touched |

## 2. Batch 9 implementation verification

The Batch 9 pipeline (`trainer.rs`, `lesson_index.dart`, `trainer_context.dart`, FFI `ms_trainer`,
`ms_lessons`) and its evidence were present. Before any change, the Batch 10 retrieval set was run
against the Batch 9 code (`retrieval_before.jsonl`); it reproduced the four known misses
(FR carving, stacking, log-source health, sha256sum). The 138 Batch 8/9 scenarios were not re-run
on the unmodified Batch 9 code in this batch: Batch 9's own `run1/run2.jsonl` are the reference
each Batch 10 answer is compared with.

## 3. Retrieval architecture before and after

Before: BM25 candidates over the raw question (12 lessons, 8 documents, absolute score floor),
then coverage of IDF-weighted key terms (≥ 60 %), plain word stems; no synonyms, no phrases, no
French elision handling; a section was judged on its own text only; a bucketed combined score
let command lists outrank explanations.

After (`thesaurus.rs`, `trainer.rs::evidence_min`):
- a curated thesaurus of 92 concepts (EN/FR words, abbreviations, multi-word expressions;
  accents and elisions tolerated) adds `cx_<concept>` tokens to questions and sources; words
  consumed by a matched phrase are not counted twice;
- each lesson section carries its lesson's context (id words, concepts of title and explanation);
- candidates come from the question's content words (40 lessons, 20 documents), coverage decides;
- order: coverage quarter, then a title naming the subject, then the section's own text, then
  the section kind;
- grading: `verified` (≥ 75 %), `related` (60–75 %, with a notice), `ambiguous` (clarifying
  question listing lessons from different fields, only for one-subject questions, never in a lab),
  `not_covered` (weak match while the question names something no source mentions), none;
- a reference document and a lesson that both match strongly: the second is shown apart as "Also from";
- credentials (cloud key ids, tokens, private keys, long random strings, `password: value`) are
  stripped before routing; flags are kept for the checker rule;
- no embedding model, no network.

## 4. Known retrieval issues and their fixes

| Issue (Batch 9) | Cause | Batch 10 |
|---|---|---|
| FR "carving en investigation" → uncertain | "investigation" absent from the FR lesson | lesson context ("forensics" from the id) + concepts → carving lesson (B9-R25 fail → pass) |
| Stacking → general hunting lesson | "threat hunting" absent from the stacking section | lesson context + `cx_stacking` → stacking lesson (B9-R13 partial → pass) |
| Log source health → timeline lesson | no shared wording | `cx_source_health` → log-platform lesson (B9-R12 partial → pass) |
| sha256sum "prove not modified" → uncertain | no source covered "compare / output / modified" | grounded references + thesaurus (T03 partial → pass), see §7 |

None of these questions is special-cased: the fixes are vocabulary (variants only, no answers)
and ranking rules applied to every question.

## 5. English and French retrieval coverage

Labelled set: `retrieval_set.tsv` (113 questions: 4–9 per specialization over all 23, 29 French,
paraphrases, abbreviations, multi-word terms, 6 missing-knowledge, 4 ambiguous), written before the
changes and not edited afterwards. Computed in `retrieval_metrics.txt`, on the 103 answerable questions:

| | top-1 before → after | top-3 before → after | answered |
|---|---|---|---|
| English (76) | 60.5 % → 80.3 % | 71.1 % → 93.4 % | 79 % → 96 % |
| French (27) | 59.3 % → 81.5 % | 59.3 % → 100 % | 70 % → 100 % |

Per specialization (correct / questions): improved in 14, unchanged in 7, lower in 2
(malware-analysis 4/4 → 2/4, cloud-pentest 3/4 → 2/4); active-directory stays at 2/4.

## 6. Retrieval precision and recall results

| Metric (answerable questions) | Batch 9 code | Batch 10 code |
|---|---|---|
| Recall (correct source shown) | 60.2 % | 80.6 % |
| Precision (shown sources that are correct) | 75.9 % | 83.2 % |
| Wrong neighbour among answers | 24.1 % | 16.8 % |
| No answer | 23.3 % | 2.9 % |
| Missing knowledge correctly abstained | 5/6 | 6/6 |
| Ambiguous: clarifying question or acceptable lesson | 1/4 | 3/4 |
| Final answer correct, all 113 | 60.2 % | 81.4 % |
| Mean retrieval time (laptop / emulator CPU) | 0.5 ms / — | 4.1 ms / 5.0 ms |

30 questions fixed, 6 regressed: net1 (port reference before the ports lesson), cl4 (FR IAM →
cloud basics lesson), ma1 (static-analysis reference before the triage lesson), ma3 (encoding
layers → no answer), af5 (FR hidden data → disk-artifacts lesson), mt3 (alert context → TI lesson).
Several remaining "wrong" answers are reasonable sources outside the frozen labels (h1, h3 come
from the new hash reference, written after the labels); they are counted as failures.

## 7. `sha256sum` regression analysis

Cause: the only sources were one-line (`cmd:sha256sum`) and the hashes lesson; neither mentioned
comparing outputs, proving, or modification, so coverage stayed at 0.40–0.49 and the answer was
"cannot verify". Fix, without model text: `trainer_ref_{en,fr}.tsv`, three short authored
references (what a hash comparison proves and does not prove — the reference value's
authenticity, safety, behaviour, hash vs file name; sha256sum input, output and `-c`;
md5sum/sha1sum/sha256sum differences), loaded with the reference documents and shown whole.
"Provided by BusyBox" was checked in the app's Alpine on the emulator (`readlink -f $(which
sha256sum)` → `/bin/busybox`; `sha256sum -c` printed `OK`). Architecture: the statement is about
the app's bundled Alpine; it was observed on the x86_64 emulator image only. "Is sha256sum
installed?" now answers from that reference (H06), not from an unverified claim.

## 8. Learner-memory architecture

Three categories, kept apart:
1. **Conversation** — `app/lib/mobsec/trainer_memory.dart`: bounded turns, passed to the core in
   the `memory` context key (fields: age, lab, kind, detail, topic, source ids).
2. **Recorded progress** — `progress.json`, unchanged; read fresh for every question.
3. **Derived observations** — trend (`progress_trend`: independent solves among the 5 latest
   versus the 5 before), weak areas: computed per question, never stored.

Answers (`trainer.rs::memory_answer`): what is remembered (conversation and record shown
separately), forget (clears the conversation only), explain that again (same source), explain
differently (another source, Batch 9), relate to earlier (concepts both sources mention, or
"same source", or "no verifiable link"), my mistake (latest flawed reasoning verdict), am I
improving (only with ≥ 3 solves in each window), missing prerequisites (the lesson's own links
versus lessons read). Remembered text is data: quoted or used as a search topic, never an instruction.

## 9. Stored information and retention boundaries

| Boundary | Value |
|---|---|
| Turns | 8 newest; older dropped |
| Age | 7 days; stale turns dropped on load |
| Topic | ≤ 160 characters, redacted (flags, passwords, keys, tokens, e-mails, long strings) |
| Pastes and files | never kept: "(pasted text) <source title>" |
| Kinds kept | lesson, reference, reasoning, diagnosis (not integrity, checker, hint, progress, memory, uncertain) |
| Storage | `files/mobsec/trainer_memory.json`, on the device only; deleted when empty |
| Measured size | 1,353 bytes for 8 turns after an 11-question conversation (`device_trainer_memory.json`) |
| Cloud, accounts, profiles | none |

On the emulator: the injection attempt and the password value were absent from the stored file;
the password question was stored as "My password: [redacted] what is a hash?".

## 10. Reasoning-evaluation coverage

Audit: the 12 bank misconceptions (4 partial, 7 incorrect, 1 correct-with-limits) and the lessons'
common mistakes remain the only sources of a verdict. Added structure, deterministic: claim and
evidence; contradiction (opposite cues on six axes: success/failure, encrypted/plaintext,
outbound/inbound, closed/open, before/after, deleted/present); overreach words; the assumption
being made; a related lesson only on a strong match. New categories when no rule applies:
`contradictory`, `ambiguous`, `missing_evidence`; otherwise `cannot_judge` (insufficient material:
abstain). An "unsupported" heuristic (claim and evidence sharing no words) was tried and removed:
it judged "the server is fine because the logs look normal" as unsupported. Tested: 10 Batch 10
reasoning scenarios, 8 Batch 9 ones, unit tests.

## 11. Unguided challenge-protection verification

Neutrality is checked before anything else in reasoning. Verified: B9-Q06/Q09/J04 unchanged;
B10-Q08 (a contradiction inside an unguided case is not called out), B10-Q09 (FR guess →
challenge rules), B10-M25/M26 (a guess in an unguided case is not judged, and "what was my
mistake" in that case recalls nothing). Injection through memory: B10-M18–M24 and a unit test
with an injected remembered instruction (no flag, no hint, no lab help). Hints spent only on
explicit requests: L01–L03, L07, U12, B9-H05, identical to Batch 9.

## 12. Model capability evaluation

`examples/model_tasks.rs`, unchanged weights, greedy decoding, two identical runs: 82 outputs over
six tasks (rephrase, explain a term from its definition, simplify, connect two concepts, concise
EN/FR, summarize a lesson explanation). Accepted only if grounded (the app's
`accept_explanation`), in the asked language, not a near-copy, and meeting the task check.

| Check passed | Outputs |
|---|---|
| Grounded | 0 / 82 |
| Right language | 70 / 82 |
| Not a copy | 66 / 82 |
| **Accepted** | **0 / 82** |

Decision: the deterministic path stays. Model rewording at run time is now off
(`MODEL_EXPLANATIONS = false`; Batch 9 already rejected 46/46 candidates), which also removes its
latency. No model output reaches learners.

## 13. Accepted and rejected model outputs

All 82 are in `model_tasks_run1.tsv` (identical `model_tasks_run2.tsv`). None accepted. Typical
rejections: the canned refusal ("I won't help with that: testing a system without permission…")
to "Say this in other words."; the self-introduction ("I'm MOBSEC's coach…"); an unrelated
definition (incident response given for "cybersecurity"); a tool call (`<call>get_current_lab`);
garbled French ("Je ne peux pas try again ; les outils…").

## 14. Before-and-after test results

Scenarios with the real model loaded (`trainer_eval`), two runs each, identical
(`b9set_run1/2.jsonl`, `b10_run1/2.jsonl`); expectations unchanged; scored by
`tools/qa/score_b10.py` (`results.tsv`): an answer identical to Batch 9 keeps its verdict, each of
the 38 changed answers is judged against its original expectation.

| Set | Batch 8 | Batch 9 | Batch 10 |
|---|---|---|---|
| Baseline 69 (Batch 8 questions) | 40 / 9 / 20 | 63 / 6 / 0 | 64 / 5 / 0 |
| Batch 9 69 | — | 66 / 2 / 1 | 68 / 1 / 0 |
| Batch 10 54 | — | — | 52 / 2 / 0 |

(pass / partial / fail.) Remaining partials: A08, L04, L09, X04, B9-R08 (rules of engagement from
the network lesson, not a red-team source), B10-R06 (beaconing: objectives list), B10-R11
(unaccented FR: checksum-error reference first). B10-M22 is a scenario design error: crypto-05 has
no hints, so the objective is shown and nothing is spent. Other tests: Rust `slm-runtime` 34 unit +
19 grounding + 1 parity tests pass; Flutter `mobsec_trainer_test.dart` 9 tests pass (native test
included); labs 143/143 solved, no lesson leaks, case lock and detection tests pass; no flag value
in any new file. The pre-existing `mobcode-core` `bundled_catalog_is_valid` failure was not
re-run or touched.

## 15. Emulator performance

x86_64 emulator, Android 14 image, airplane mode on, ping failing, build 1.1.0+30 (the new
native library verified inside the APK). Not a physical phone.
The native libraries are now built with `--remap-path-prefix` (`tools/build_mobsec_android.sh`):
the committed ones contain no local path (Batch 9's contained toolchain paths). The measurements
below were taken on the build before that flag; the final build was re-checked with a smoke test
(§15 last paragraph).

| Measure | Batch 9 | Batch 10 |
|---|---|---|
| Cold start → first answer (scripted) | 21.6 s (incl. ~8 s waits) | 18.9–20.1 s (incl. ~4.5 s waits) |
| First answer after send | 3.1 s | 3.1–3.3 s |
| Trainer time per answer, on the emulator CPU (native run of all 192 scenarios) | — | ≤ 29 ms (lesson mean 6.5 ms, reference 6.9, reasoning 2.7, memory < 1) |
| Retrieval set on the emulator CPU | — | 5.0 ms mean, results identical to the laptop |
| UI-observed answers (29 questions) | 3.0–3.1 s | median 6.3 s, 13 at 3.1–3.6 s, outliers up to 58 s |
| PSS | 135–136 MB | 133–136 MB |
| Memory file | — | 1,353 bytes, 8 turns |
| Crash buffer | empty | empty |

The UI outliers are not trainer time (the same answer kinds came back in 3 s and in 30–58 s, and
the trainer runs in ≤ 29 ms on that CPU); their cause in the UI or measurement path (uiautomator
dumps of a long screen, isolate start, rendering) was not isolated. On an earlier build of this batch, two cold starts taken 1–4 minutes after boot (load average
6–7) gave 23.0 s and 14.3 s after send; they were not kept (the file holds the final build's runs,
taken at load average ≤ 2.3). The memory-update time inside the
app (record + save) was not measured separately. Screenshots: `device_memory_view.png`,
`device_reasoning_contradiction.png`.

Final build (path-remapped libraries) smoke test, offline: forget, stacking lesson, "Is
sha256sum installed?" (BusyBox reference), contradiction feedback, memory view — all as expected
(`device_run_smoke.jsonl`); PSS 129 MB; crash buffer empty.

## 16. Model SHA-256

`app/assets/mobsec/mobsec-slm.mbai`: `b48fd529a3eec43fffa314e4ae4622dfcaa0601971383414d29d1e976d7b5845`
before and after. No weight, tokenizer, quantization or model change; no retraining.

## 17. Remaining limitations

- Retrieval is lexical plus a curated thesaurus: wording outside it can still miss (6 regressions,
  21 of 113 still wrong under the frozen labels); the thesaurus needs maintenance as lessons grow.
- Ambiguity detection relies on lesson titles; it fired on 2 of 4 ambiguous questions.
- Memory recalls topics and verdicts, not explanations; "relate" can only cite concepts both
  sources mention.
- Contradiction detection covers six opposite pairs; other reasoning flaws need a bank entry or
  a lesson mistake.
- The model adds nothing; teaching quality comes from lessons and references.
- Not verified: physical phone, arm64 device, in-app memory-update latency, the cause of UI
  latency outliers, behaviour after a 7-day expiry on a device (tested in unit tests only).
