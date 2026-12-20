# mdetect: the detection-rule engine

`labs/mdetect.py` (one file, standard library only), shipped inside each detection lab and tested by `labs/test_mdetect.py`. It is a teaching engine, not Sigma and not a SIEM.

## Rule language
```
title SSH brute force
where event == ssh_fail                 # ==  !=  contains  !contains  in  matches  !matches
count by src >= 10 within 60            # optional threshold
```
- All `where` clauses must hold (AND).
- `count by F >= N within S` alerts on every matching event that lies in a window of S seconds holding at least N matching events with the same F.
- `#` starts a comment only at the start of a line, so a `#` inside a value (`'\s*#`) is kept.

## Safety and limits
| Requirement | How |
|---|---|
| No code execution | Rules and logs are parsed as data: no `eval`, no imports from input. A test checks that a Python-looking value stays a literal. |
| Explicit validation | Every line must be `title`, `where` or `count`. Field names must match `[A-Za-z_][A-Za-z0-9_.]{0,63}`. Unknown operators and empty values are rejected, and only one `count` clause is allowed. Errors name the line (`rule.txt:4: …`). |
| Safe regex | ≤ 120 characters; no backreferences or lookaround; nested quantifiers such as `(a+)+` are rejected; fields are cut to 2,000 characters before matching. The nested-quantifier check is a heuristic: it blocks the classic catastrophic shapes, not every slow pattern. The other bounds limit the cost of whatever remains. |
| Bounded input | ≤ 5 MB per file, ≤ 50,000 events, ≤ 4,096 characters per line, ≤ 40 rule lines, rule file ≤ 64 KB. |
| Malformed logs | Each of these is an error naming the line; nothing is skipped silently: invalid JSON, a non-object, a missing or duplicate `id`, a non-numeric `ts` when a threshold needs it. |
| Determinism | Sets are sorted for output and the completion code; the input order doesn't matter (tested with a reversed log and 20 repeated runs). |
| Explainable | `explain RULE LOG ID` prints each clause with its value and result, and for thresholds the group size and the fullest window. |

## Evaluation methodology
- Each detection lab has a **dev** set with labels (`dev_labels.txt`) and a **held-out test** set without labels.
- `check` prints true positives, false positives and misses on dev, then a **completion code** that hashes the exact set of test events the rule alerts on.
- The lab accepts that code only if the set equals the attack events. The answer is not in the archive: the builder (`labs/soc_labs.py`) computes it from a reference rule that it first checks against the generator's own ground truth, on both sets. The reference rule is not shipped.
- Over-fitting is caught by design. In det-02, a rule naming the dev day's parent processes scores perfectly on dev (0 false positives, 0 misses) but raises 2 alerts on a test day that holds 7 attacks (checked).
- Limit: any offline checker can be edited by the learner; doing so only fools the learner. Labels on dev are visible by design.

## Tests (`python3 -m unittest labs/test_mdetect.py`: 18 tests)
- **Detections:** correct detections; missed detections; false positives; a partial window that is a miss rather than a crash; every operator.
- **Determinism:** repeated execution, input order, and a completion code that depends on the exact set.
- **Rules:** invalid rules (11 kinds) and unsafe regexes (6 kinds); error line numbers; no code execution.
- **Logs:** malformed logs (6 kinds); empty input.
- **Scale:** 50,000 events within limits, and rejection beyond them; long-field truncation.
- **CLI:** `check` output and its exit codes.

Passed on the laptop and inside the app's Alpine Linux (Python 3.14) on the emulator: 18/18 in about 2 s.
