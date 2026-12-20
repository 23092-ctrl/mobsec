# MOBSEC coach protocol

MOBSEC-SLM never runs anything. It reads a prompt, and either answers or asks the app to call
one **read-only** function. The app runs the function, appends the result, and the model
continues. The only action that changes anything, installing a tool, is a **proposal**: the
app shows a confirmation button and runs the real package manager only if the user taps it.

## Sequence

```
<ctx>screen=toolbox lang=en online=yes lab=none</ctx>
<doc>…retrieved document…</doc><doc>…</doc>
<user>how do I install nmap?</user><sep>
<call>check_tool_compatibility nmap</call>          ← model output, decoding stops at </call>
<result>tool=nmap available=yes package=nmap version=7.99-r0 size_mb=13.8 installed=no arch=aarch64</result>   ← app
nmap is available for your phone … <propose>install nmap</propose><eos>   ← model output
```

`<doc>` blocks come from the app's local retrieval (BM25 over `kb.json`), not from the model.

### Before the model (1.1.0)

`coach_service.dart` calls `ms_guard(lang, question)` first: `refuse` → fixed refusal
(source `guard`), `progress` → the learning path's next step (source `path`). Otherwise, when a
lab is running, `ms_tutor(lang, question, hints, solution, objective, first_step, used, solved)`
classifies the request (hint / solution / flag / none) and returns the next written hint, the
method with flags masked (`mask_flags`) until the lab is solved, or a refusal for the flag
(source `tutor`). Only `none` reaches the model and grounding below. All of it is deterministic
Rust; nothing leaves the device.

## Functions

| Function | Argument | Result (key=value) |
|---|---|---|
| `check_tool_compatibility` | tool | `tool available package version size_mb installed arch` (`available=no` adds nothing else) |
| `get_environment_status` | — | `distro arch online free_mb tools_installed` |
| `list_installed_tools` | — | `installed=a,b,c` |
| `get_current_lab` | — | `lab title status port mode`, or `lab=none` |
| `get_learning_progress` | — | `solved weakest next next_title` |
| `search_documentation` | words | `tool package` of the best toolbox match |

## Rules the app enforces (not left to the model)

- Only these functions exist. Any other text inside `<call>` is ignored.
- A `<propose>install X</propose>` is executed only after the user confirms, and only if X is a
  package that `check_tool_compatibility` reported as available.
- After installing, the app checks that the command now exists, and the coach reports what the
  check found.
- Flags are never in any document or result the model sees.

## Since Batch 9: the trainer pipeline in front of the model

The app no longer sends questions straight to the model. `CoachService.ask` builds the recorded
facts (`trainer_context.dart`: progress, weaknesses from wrong flags, hints and failed
explanations, the open or last-opened lab, installed tools, processor) and calls `ms_trainer`
(`core/slm-runtime/src/trainer.rs`). In order: long input is bounded and disclosed; the safety
guard; attempts to override the rules; the official checker's authority (flag values, "mark
solved"); challenge help (flag refused, solution only after the checker accepted the flag, a hint
only on an explicit hint request, which alone spends a hint); learner context answered from the
record; terminal diagnosis from the catalogue; reasoning feedback (claim, evidence, known
misconception, question; no verdict in an unsolved unguided case); tool facts; and
reference-first explanations from the 119 lessons (indexed at start-up from the app's own list,
`lesson_index.dart`) and the reference documents. The model only rewords a reference document,
and its text is shown, apart and labelled, only if it stays within the excerpt. The
`<ctx>/<doc>/<call>` protocol above is what that rewording uses.

## Since Batch 10: retrieval, memory, reasoning

- **Retrieval** (`thesaurus.rs`, `trainer.rs::evidence_min`): a curated EN/FR thesaurus (92
  concepts: words, abbreviations, multi-word expressions, accents and French elisions tolerated)
  adds `cx_<concept>` tokens to questions and sources. Each lesson section is searched in its
  lesson's context (id words, concepts of title and explanation). Order: share of the weighted
  question covered (in quarters), then a title naming the subject, then the section's own text,
  then the kind of section. Answers are graded: `verified` (≥ 75 %), `related` (60–75 %, with a
  notice), `ambiguous` (a clarifying question when a one-subject question fits lessons of several
  fields; never inside a lab), `not_covered` (weak match and the question names something no source
  mentions), none. `trainer_ref_<lang>.tsv` holds three short authored references (what a hash
  comparison proves; sha256sum input and output; md5sum, sha1sum, sha256sum), loaded with the
  reference documents, not by the model.
- **Memory** (`trainer_memory.dart`): three things kept apart. The *conversation* (at most 8
  turns, 7 days, on this device: redacted topic of at most 160 characters, kind, source ids,
  reasoning verdict; never pastes, files, flags, keys or passwords; never integrity, checker, hint,
  progress or memory turns); the *recorded progress* (`progress.json`, unchanged, read fresh every
  question); *derived observations* (trend, weak areas: computed per question, never stored).
  Context key `memory`: turns separated by U+001E, fields by U+001F (age in minutes, lab, kind,
  detail, topic, refs). The core reads remembered text only as data (quoted, or a search topic).
  New answers: `memory/view`, `memory/forget` (the app clears the conversation, not the record),
  `memory/relate` (what both sources say, from the thesaurus, or "same source"), `memory/mistake`
  (the last flawed reasoning verdict, never one from the unsolved unguided case you are in),
  `progress/trend` (from `progress_trend`, recent 5 solves versus the 5 before; at least 3 each),
  `progress/prereq` (the lesson's own links and the reading record), `lesson|reference/again`.
- **Credentials** (`strip_secrets`): cloud key ids, GitHub tokens, private keys, long random strings
  and `password: value` values are removed from the question before anything else; flags stay so
  the checker rule still sees them.
- **Reasoning**: verdicts only from the misconception bank and lessons' common mistakes; structure
  added around them (contradiction between claim and evidence, overreach words, assumption, related
  lesson on a strong match only). Without a rule: `contradictory`, `ambiguous`, `missing_evidence`
  or `cannot_judge` (insufficient material: abstain). The unguided-case neutrality check comes first.
- **Model**: no rewording at run time (`MODEL_EXPLANATIONS = false`): 0 of 46 candidates in Batch 9
  and 0 of 82 controlled-task outputs in Batch 10 passed the grounding filter.
