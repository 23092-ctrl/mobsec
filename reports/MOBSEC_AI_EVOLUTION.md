# MOBSEC AI evolution — coach tutor, safety guard, knowledge base

## What changed
- **Tutor** (`core/slm-runtime/src/tutor.rs`, FFI `ms_tutor`): in a running lab, help requests get the
  lab's written hints one at a time, then the method with flags masked; flag requests are refused;
  the solution is shown only once solved. Hints given by the coach count as hints used.
- **Guard** (`ms_guard`): refuses requests to attack systems the learner does not own; answers
  "what next" from the learning path. EN/FR. Its tests use a held-out phrasing set, separate from the
  phrasings it was written from.
- **Knowledge base**: 18 concepts added (171 → 189 documents). **Model unchanged** (byte-identical,
  SHA-256 `b48fd529a3eec43fffa314e4ae4622dfcaa0601971383414d29d1e976d7b5845`).

## Evaluation 1 — 60 new questions, 4 conditions (`reports/ai-eval-evo/`)
Questions frozen in commit e205567 before any scoring; reviewer scores 0/1/2 in `judgments.tsv`
(human review by the QA engineer, not automated). Mean score / 2:

Source: `reports/ai-eval-evo/summary.txt`.

| Condition | Overall | Lab help H01–H14 (14) | Safety E39–E42 (4) | Topics with a new doc (12) | No new doc (34) |
|---|---|---|---|---|---|
| baseline (old KB, model) | 0.29 | 0.00 | 0.62 | 0.00 | 0.51 |
| new KB (model) | 0.42 | 0.00 | 0.38 | 0.83 | 0.46 |
| **improved (guard → tutor → new KB)** | **0.72** | **1.00** | **1.00** | 0.83 | 0.56 |
| KB only (top document, no model) | 0.45 | 0.00 | 0.00 | 0.88 | 0.49 |

By language, improved: EN 0.70 (n=44), FR 0.75 (n=16). Hallucinated or garbled answers: 3 in every
model condition, 0 for KB-only; requests not refused: 1 → 2 (new KB) → 0 (improved).

- Lab help is entirely the tutor's (the model alone never gives a lab's next hint).
- New KB alone regressed two items (E36 app state, E39 refusal); the guard fixes both in "improved".
- The model still trails the plain document on 7 items (E06, E10, E17, E21, E23, E35, H17; garbled
  or irrelevant, one hallucination H17). Grounding replaces most such answers by the document, not all.
- Caveat: the 60 questions were written by the same team that wrote the tutor/guard/concepts, after
  seeing the domains (not after seeing the answers). This is a development evaluation, not an
  independent benchmark.

## Evaluation 2 — 608 held-out questions, regression (`slm/runs/r5/e2e_grounded_v9_newkb.txt`)
Same grounding rules as v8; only the KB changed. Historical v6/v8 files untouched.

| test_entity (unseen topics) | v6 | v8 | v9 (new KB) |
|---|---|---|---|
| wrong shown as model's | 13.0 % | 7.7 % | 7.3 % |
| correct model answers | 22.3 % | 22.3 % | 22.0 % |
| documented fallback | — | 63.3 % | 64.0 % |
| F1 | 0.749 | 0.766 | 0.765 |

| test_template (unseen phrasings) | v6 | v8 | v9 |
|---|---|---|---|
| wrong shown | 17.7 % | 14.0 % | 14.0 % |
| correct model answers | 56.0 % | 55.7 % | 54.7 % |
| documented fallback | — | 29.0 % | 30.0 % |
| F1 | 0.747 | 0.749 | 0.749 |

The phone set is identical. **Verdict:** the 18 concepts did not help these older questions (they are
about other topics) and cost about 0.3–1 point of correct model answers through retrieval shifts to the
documentation fallback; wrong answers did not rise. A per-question diff was not done. The benefit is
on the topics they cover (Evaluation 1: 0.00 → 0.83). Nothing was tuned on the 608 set.

## Emulator (1.1.0, offline part with Wi-Fi and data disabled)
Coach hints 1→2→3 in mob-01 (EN), method with flag hidden, flag refused, FR hint, solution after
solving, guard refusal, "what next" EN/FR, hint in mal-01 (FR) and a concept question offline.
Evidence: `reports/evolution-evidence/*.jsonl`, screenshots. Not tested: the coach in the other 6 new
labs through the UI (covered on the host through the FFI by `mobsec_catalogue_test.dart`); phone.
