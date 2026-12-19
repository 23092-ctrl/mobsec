# MOBSEC: SLAY HACKS 2026 submission

**A cybersecurity training lab that fits in a phone and works offline: learn, practise on real
labs, ask a coach that says when it doesn't know, and export a record anyone can check.**

## 1. Problem

Learning practical security usually needs a laptop, a stable connection, a cloud lab
subscription, and English. Many students have none of these, but they do have an Android
phone. Phone apps that teach "cybersecurity" are mostly quizzes: you never touch a real shell,
a real service or a real log. And AI tutors answer confidently even when they are wrong, which
is worse than no answer for a beginner who cannot tell the difference.

## 2. Target users

Students and self-learners, beginners first, who have a phone and an irregular connection,
in English or French.

## 3. Solution

MOBSEC turns an Android phone into a training station:
- **Learn:** 19 lessons, each with commands to try, a quiz and the lab that practises it.
- **Labs:** 50 labs, levels 0 to 7, inside a real Alpine Linux on the phone. Services run on
  127.0.0.1, and flags are checked offline against a hash.
- **Coach:** MOBSEC-SLM, our own 7.47M-parameter model trained from scratch, runs on the phone.
  Its answers are checked against the local documentation before they are shown.
- **Verify:** a learning receipt the learner can export and anyone can check offline.

## 4. The loop: diagnosis → lab → sourced hint → verifiable proof

1. **Diagnosis.** Bayesian Knowledge Tracing per skill (`app/lib/mobsec/progress.dart`):
   - solved labs raise the estimate, less when hints were used;
   - wrong flags lower it;
   - Home and the coach's `get_learning_progress` recommend the next lab for the weakest skill.
2. **Lab.** A real exercise, for example:
   - `ls -la` to find a hidden file;
   - `john` against a leaked hash;
   - `curl` against a deliberately vulnerable local server.
3. **Sourced hint.** The coach answers from the installed documentation. When its answer is not
   supported, it says *"Je ne sais pas encore répondre avec certitude"* and shows the document
   excerpt and the lesson instead.
4. **Proof.** *Profile → Verify* exports what was solved, with a SHA-256 of a canonical record.
   `tools/verify_receipt.py` checks it on any computer, offline.

## 5. Practical labs

Every lab is a `.tar.gz` installed into `/root/labs/<id>`. The catalogue stores only the flag's
SHA-256. `labs/verify_labs.py` solves every lab the way a student would, with the real tools:
**50/50 solved**.

| Level | Track | Examples |
|---|---|---|
| 0 | Linux basics | hidden files, permissions, grep, pipes, archives, processes |
| 1 | Linux and networking | UID 0 accounts, environment variables, find by size, banner grab, port scan |
| 2 | Crypto and passwords | encodings, Caesar, XOR, salted hashes, john, hydra, a scripting race |
| 3 | Web | robots.txt, headers, cookies, SQL injection, path traversal, a forged token |
| 4 | Network security | sniffed passwords and scanners in packet captures |
| 5 | System security | writable cron scripts, shell history, secrets in configs, sudo rules |
| 6 | Forensics and SOC | logins at night, brute force in logs, documents as zips, attack timeline |
| 7 | Advanced | reversing a checker, data in image pixels, chained web bugs |

The labs run on the phone's own loopback and target nothing outside it.

## 6. AI architecture

```
question ─▶ BM25 search over the local knowledge base (171 documents, EN/FR)
          ─▶ MOBSEC-SLM (int8, Rust) reads the documents ─▶ answer, or a call to one of
             six read-only app functions (tool compatibility, environment, installed tools,
             current lab, progress, documentation search) ─▶ the app runs it ─▶ answer
          ─▶ grounding (Rust) ─▶ what the learner sees, with its source
```

## 7. The local model and its actual role

MOBSEC-SLM is a 7.47M-parameter decoder-only transformer trained from random weights on
Google Colab (`slm/`). It is small on purpose, so it can run on a phone. Its job:
- **understand the question:** which tool, command, error or concept; whether to call an app
  function; whether to decline (flag requests, targets outside the labs);
- **write the answer** from the retrieved documents and the function result.

It is not a general chatbot, and it is not trusted on its own.

## 8. Retrieval and grounding

The knowledge base (`slm/kb/`) is curated text plus facts from Alpine 3.24 aarch64's package
index: which tools exist for the phone, their versions and sizes.

The grounding layer (`core/slm-runtime/src/grounding.rs`) shows the model's answer only when
the evidence supports it:
- the answer is supported by the document the question is about, and names its subject;
- its versions and sizes come from the evidence;
- package names exist in the catalogue;
- every number appears in the evidence (the model still remembers "21 labs"; the app has 50);
- status claims come with the function that reports them;
- there are no leftover placeholders.

Otherwise the learner sees the facts the app checked, a verbatim excerpt of the right document
with its lesson, or an explicit "nothing in the local knowledge base". Every message shows its
source: **MOBSEC-SLM**, **From the documentation**, **What the app checked**, or **Not in the
local knowledge base**.

## 9. Rust runtime

`core/slm-runtime` is MajorBacAI's int8 inference engine, adapted: no dependencies, generation
with repetition penalty, the tokenizer, BM25 search, the coach protocol and the grounding
layer. `core/mobsec-ffi` exposes it to Flutter as a C ABI (`ms_init`, `ms_coach_begin`,
`ms_coach_finish`, `ms_search`). It is cross-compiled for Android with the NDK linker
(`tools/build_mobsec_android.sh`).

## 10. Offline

These work without a network once the app and its Linux environment are installed:
- lessons;
- installed labs and flag checks;
- the coach (model, knowledge base, functions);
- the terminal and the tools already installed;
- the receipt and its verification.

These need internet once: the Linux environment, and installing tools with Alpine's package
manager.

## 11. Learning receipt and independent verification

- **Format:** `{"payload": {version, device, solved[{id, ts}], skills, hints, wrong}, "sha256"}`,
  defined in `app/lib/mobsec/receipt.dart`:
  - `device` is a random per-install identifier, not a hardware or account ID;
  - mastery is stored in integer thousandths, so Dart and Python serialise it identically.
- **Canonical JSON:** sorted keys, no whitespace, UTF-8, integers and strings only. Dart and
  Python apply the same rules, and both files document them.
- **Verifier:** `tools/verify_receipt.py`, Python standard library only:
  - prints VALID (exit 0) or INVALID (exit 1; exit 2 if unreadable);
  - lists the solved labs and skills;
  - tested on an exported receipt, a copy with one changed byte, malformed JSON and a missing
    field (`app/test/mobsec_receipt_test.dart`).
- **What it proves:** integrity, meaning the record was not changed after export. **What it
  does not prove:** who made it. Without a secret key, someone who edits the payload can also
  recompute the hash. It is not a certificate.

## 12. What is reused and what is new

| Part | Origin |
|---|---|
| Linux environment (Alpine under proot), terminal, code editor, the "Linux" tab | **Reused** from my earlier project MobCode v0.9.0, imported unchanged in commit `c0ba6f2` (MobCode's base was written Oct 18–20, 2026) |
| int8 transformer runtime | **Adapted** from my earlier project MajorBacAI |
| MOBSEC app (`app/lib/mobsec/`: Home, Learn, Labs, Coach, Profile, Toolbox, Verify), the 50 labs and their verifier, BKT progress, the coach protocol and FFI, the knowledge base, MOBSEC-SLM (data generator, tokenizer, training, evaluation), the grounding layer, the receipt and its verifier | **New** for SLAY HACKS (Dec 16, 2026 onwards) |

The code was written with an AI coding assistant. The training data is synthetic, generated
from the curated knowledge base.

## 13. Evaluation results

All numbers from files in the repository; nothing typed by hand.

- **Raw model, held-out questions** (`slm/runs/r5/eval_report.json`, 600 per split, Colab):
  - unseen tools and concepts: function call accuracy 0.872, answer F1 0.475, invented
    package names 7.3%;
  - unseen phrasings: call accuracy 0.712, answer F1 0.652, invented package names 3.3%.
- **What the learner sees**, end to end (`slm/runs/r5/e2e_grounded_v5.txt`, 608 questions, same
  model outputs scored without and with grounding):

  | | Shown F1 | Model answers shown that look wrong (F1 < 0.5) |
  |---|---|---|
  | unseen topics, before grounding | 0.568 | 33.0% |
  | unseen topics, **with grounding** | **0.749** | **13.0%** |
  | unseen phrasings, before grounding | 0.662 | 22.3% |
  | unseen phrasings, **with grounding** | **0.747** | **17.7%** |

  Exact match on unseen phrasings dropped slightly (0.570 → 0.557): grounding sometimes
  replaces a correct answer with its source document. "Looks wrong" is word overlap with a
  reference, a proxy for correctness.
- **Regressions:** the five answers run 5 gave on a phone and in evaluation ("aide sur export",
  "comment utiliesr export ?", "que fait proot ?", "que fait cat ?", "c'est quoi la
  cybersécurité ?") were shown as the model's. Those answers are now replaced by the right
  document; with the real model, each question shows either that document or an on-subject
  model answer (`core/slm-runtime/tests/grounding.rs`, `app/test/mobsec_coach_test.dart`).
- **Number rule:** a firm refusal, a correct install answer and a made-up package are each
  checked by a regression test, including cases found by the v4 run.
- **Labs:** 50/50 solved by `labs/verify_labs.py` with the real tools.
- **Receipt:** VALID for an exported receipt, INVALID for one changed byte, a missing field or
  malformed JSON (`app/test/mobsec_receipt_test.dart`).

Details: `docs/model-card.md`.

## 14. Known limitations

- **Testing:** a full QA round on an Android 14 emulator (x86_64) ran the release APK end to
  end: 50/50 labs solved inside the app's own Linux, the coach offline, progress, receipts
  (`reports/mobsec-qa/`). It found and fixed six defects, one critical: before 1.0.1, the 17
  labs with a service could not start it in the app. On a real phone (Redmi, arm64, Android 15):
  linux-01 in the terminal and the coach's tool install; the 1.0.1 service fix has not yet been
  run on the phone.
- **Coach fallbacks:** when the knowledge base has no document on a topic (robots.txt, path
  traversal…), the documentation or facts shown instead are often off-target. They are
  labelled as uncertain, but unhelpful.
- **Flag requests:** the model does not reliably give its fixed refusal to "give me the flag"
  (it may answer with the hints documentation). No flag can leak: the app stores only hashes.
- **The coach is small:** it is often wrong outside its documents. Grounding catches what its
  rules can see; it cannot check every clause of an answer that names the right subject and
  copies enough of the right document.
- **The receipt is integrity only:** it has no signature, so it proves no identity.
- **proot is not a security sandbox.** Labs are confined to `/root/labs` and their services
  listen only on 127.0.0.1.
- **Android limits** on unrooted phones: no raw sockets, no live capture, no ports below 1024.
  The labs are designed around these limits.
- **Missing lessons:** 19 lessons for 50 labs, so the newest labs have objectives and hints but
  no dedicated lesson yet.
- **No real-user data.** There is no evidence yet of learning outcomes or adoption.

## 15. Setup

```bash
git clone <repo> && cd mobsec
python3 labs/build_labs.py && python3 labs/verify_labs.py          # labs, solved with real tools
(cd core && cargo test -p slm-runtime -p mobsec-ffi)                # runtime, grounding, FFI
(cd core/slm-runtime && cargo test --release --test grounding -- --ignored)   # with the real model
./tools/build_mobsec_android.sh                                     # libmobsec_core.so (NDK)
cd app && flutter test && flutter build apk --release --target-platform android-arm64
python3 tools/verify_receipt.py mobsec-receipt-YYYY-MM-DD.json      # check an exported receipt
```

The demo plan is in `docs/demo-script.md`.
