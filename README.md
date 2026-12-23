<p align="center"><img src="docs/logo.png" alt="MOBSEC logo" width="200"></p>

# MOBSEC

**Learn cybersecurity, practise on real labs and get help from an AI coach, entirely on your
phone, offline, with no account.**

MOBSEC turns an Android phone into a cybersecurity training station:
- **Learn:** a roadmap from absolute beginner upwards, with tutorials in English and French.
- **Labs:** real hands-on labs that run inside a real Linux (Alpine) on the phone, with
  services on 127.0.0.1, and flags checked offline.
- **Coach:** **MOBSEC-SLM**, our own small language model, trained from scratch and run on the
  phone. It explains commands, errors and concepts, and checks your environment. Its answers
  are shown as its own only when the local documentation supports them; otherwise it says it
  doesn't know and shows the document.
- **Verify:** a learning receipt (solved labs, skills) with a SHA-256 of a canonical record,
  which anyone can check offline with `tools/verify_receipt.py`.

How it fits together, what is reused and what was measured: [docs/submission.md](docs/submission.md).

## Install and try it (version 1.1.1)

1. Download from the [latest release](https://github.com/23092-ctrl/mobsec/releases/latest) (Android 7+):
   **`MOBSEC-1.1.1-arm64.apk`** for phones, **`MOBSEC-1.1.1-x86_64.apk`** for Android emulators on a PC and x86
   Chromebooks (its Linux packages download on first install). Checksums: `SHA256SUMS.txt`.
   Allow "install unknown apps" for your browser or file manager. 32-bit ARM phones are not supported.
2. Open MOBSEC. **Home → Learn** for the roadmap, **Labs** for hands-on labs, **Coach** for the AI tutor,
   **Linux** for the IDE.
3. Labs and the IDE need the built-in Linux: **Linux → Install Linux** (about 4 MB, once).
4. Optional online AI: **Coach → settings icon → BYOK**, endpoint `https://api.groq.com/openai/v1`, model
   `openai/gpt-oss-120b` (or any OpenAI-compatible provider), paste your own API key, save. Offline needs nothing.

Demo video: see the Devpost page (`submission/slayhacks/` holds the script, storyboard and verification notes).

## What 1.1.x contains

| Part | What it does |
|---|---|
| **Curriculum** | 23 specializations × 5 stages (115 stages), 119 lessons (EN/FR), 143 practical labs, a roadmap from foundations to professional simulations |
| **Labs** | real local services on 127.0.0.1 inside Alpine Linux on the phone; flags checked offline (only their hashes are stored) |
| **IDE** | project templates (Python, Node, React, Flutter, Go, Rust, HTML/CSS/JS…), explorer, editor, run tasks, terminal, built-in web server with live preview, 228 language extensions |
| **AI tutor** | four modes: **Offline** (default, local MOBSEC-SLM, no external requests), **BYOK** (your own key; becomes the main coach after one consent), **Hosted** (MOBSEC gateway in `gateway/`, tested live, not deployed), **Automatic** (Hosted when a gateway is configured, else local) |
| **Safety** | one central policy for every online request: consent, bounded payload (question + public lesson excerpts), never flags, lab data, files or keys; unsolved labs stay local; flag-shaped questions and answers are refused; keys in Android secure storage |

Tests (Dec 23, 2026): gateway 9/9, AI-tutor suites 72/72, full Flutter suite 307 passed / 12 skipped.
The sections below describe the coach model and the first 50 labs in detail.

## What is new, and what is reused

| Part | Origin |
|---|---|
| Linux environment (Alpine under proot), terminal, code editor, workstation | **Reused** from my earlier project [MobCode](https://github.com/23092-ctrl/mobcode) (base written Oct 18–20, 2026), imported unchanged in commit `c0ba6f2` |
| Model runtime (int8 transformer in Rust) | **Adapted** from my earlier project MajorBacAI |
| MOBSEC app (Home, Learn, Labs, Coach, Profile, Toolbox, Verify), labs, lab manager, flag checking, skill model, coach bridge, MOBSEC-SLM (data, tokenizer, training, evaluation), knowledge base, grounding layer, learning receipt and its verifier | **New** for SLAY HACKS (Dec 16 onwards) |

## MOBSEC-SLM, the coach

- **Architecture:** a decoder-only transformer with **7.47M parameters**, trained from random
  weights on Google Colab (T4). Own 4,096-token vocabulary, context of 384 tokens, int8 on the
  phone (7.7 MB). The app embeds **run 5** (SHA-256 `b48fd529…7b5845`). [Model card](docs/model-card.md).
- **What it does:** it reads the documents found by local search
  ([kb.json](slm/kb/kb.json): 171 documents on tools, commands, errors, concepts and features,
  in English and French). Then it either answers, or asks the app for one of six **read-only**
  functions ([protocol](docs/coach-protocol.md)): tool compatibility, environment status,
  installed tools, current lab, learning progress, documentation search.
- **The app, not the model, acts.** It runs the function. An installation is only *proposed*;
  it runs through Alpine's package manager after the user confirms, and the app then verifies
  that the command exists.
- **Grounding** ([grounding.rs](core/slm-runtime/src/grounding.rs)): the model's answer is
  shown, labelled MOBSEC-SLM, only if:
  - its versions, sizes and packages appear in the function result or the documents;
  - a question naming a documented tool, command or concept gets an answer that names it and is
    supported by *that* document;
  - install names exist in the tool catalogue;
  - it has no leftover placeholders.

  Otherwise the learner sees "I can't answer this with certainty yet", followed by the facts
  the app checked, a verbatim excerpt of the right document with its lesson, or a plain "the
  local knowledge base has nothing on this". Every message shows its source.
- **Real facts:** tool availability, versions and sizes come from Alpine 3.24 aarch64's
  official package index. sqlmap, binwalk, hashcat and foremost are not available there, and
  the coach says so.

**Training and evaluation** (all scripts in `slm/`, numbers from `evaluate.py` and the Rust
end-to-end test):
- **Data:** generated from the knowledge base. Splits are made by *entity* (tools, commands and
  topics never seen in training) and by *question template*, plus a validation split for
  choosing the checkpoint.
- **Run 1** memorised its topics: on unseen ones, its loss rose while the training loss reached 0.
- **Run 2** added thousands of synthetic entities (real descriptions under invented names), so
  the model has to read the document. Unseen-entity loss went from 8.7 to 0.63.
- **Run 4** trained on exactly the documents the app's search retrieves (historical: on its own
  held-out entities, correct function call 94%, invented package names 4.7%).
- **Run 5**, the model in the app, adds greetings, plain-language questions about the app and
  the real lab catalogue. On held-out entities (`slm/runs/r5/eval_report.json`, raw output):
  - correct function call: 87.2%;
  - answer F1: 0.475;
  - invented package names: 7.3%.

  Run 4 and run 5 were evaluated on different held-out sets, so these numbers are not a
  like-for-like comparison.
- **What the learner sees**, end to end, with grounding (`slm/runs/r5/e2e_grounded_v5.txt`): on
  unseen topics, wrong-looking answers shown as the model's fall from 33.0% to 13.0% and shown
  F1 rises from 0.568 to 0.749; on unseen phrasings, from 22.3% to 17.7% and 0.662 to 0.747,
  with exact match slightly down (0.570 → 0.557) ([details](docs/model-card.md)).

## Labs (first release; the catalogue has since grown to 143)

50 labs, levels 0 to 7, each a `.tar.gz` with its SHA-256 in `app/assets/mobsec/labs.json`.
Only the **hash** of each flag is stored, never the flag. `labs/verify_labs.py` solves every lab
with the real tools, the way a student would, and checks the flag: **50/50 solved**. The table
lists the first 21; the other 29 (`labs/hero_labs.py`) add Linux users and environment, port
scanning, Caesar/XOR/salted hashes, a scripting race, SQL and command injection, path
traversal, forged tokens, scans and split passwords in packet captures, system security (cron,
history, configs, sudo), incident timelines and three advanced chains.

| Track | Labs | Tools practised |
|---|---|---|
| Linux basics | hidden files, permissions, grep across 120 files, counting with pipes, nested archives, processes | `find`, `chmod`, `grep`, `wc`, `tar`, `unzip`, `file`, `ps` |
| Crypto | encodings (base64, hex, ROT13), matching a SHA-256 | `base64`, `xxd`, `sha256sum` |
| Passwords | crack an MD5 with a wordlist, brute-force a router login, open a locked zip | `john`, `hydra`, `unzip` |
| Logs | night-time logins, a SQL injection attempt | `grep`, `awk` |
| Web (local servers) | robots.txt, hidden folders, response headers, a trusted cookie | `curl`, `ffuf` |
| Networking | talk to a TCP service, read a password from a packet capture | `nc`, `tcpdump` |
| Forensics | image metadata, a zip disguised as a PDF | `strings`, `exiftool`, `file` |

Modes go from guided (every step) to unguided (an objective only). Each lab lists its tools
with a one-tap install, and the Toolbox has a starter kit with every tool the labs use. Each lab
has a **Reset**, which reinstalls its original state from the archive.

**Learn (first release; now 119 lessons):** 19 lessons in English and French, from "What is cybersecurity?" to reading network
traffic, each with commands, a quiz and the lab that practises it.

## Skill model

Bayesian Knowledge Tracing per skill:
- **Evidence:** solved labs raise the estimate (less when hints were used), and wrong flags
  lower it.
- **Use:** the Home screen and the coach recommend the next lab for the weakest skill.
- **Reliability:** with fewer than three observations, the estimate is shown as "few data".

## Build

```bash
python3 slm/build_kb.py                 # knowledge base (needs slm/fetch_apkindex.sh once)
python3 labs/build_labs.py              # lab archives
./tools/build_mobsec_android.sh         # libmobsec_core.so (Rust → Android, NDK)
cd app && flutter build apk --release --target-platform android-arm64
(cd core && cargo test -p slm-runtime -p mobsec-ffi)   # coach, search, parity, grounding, FFI
(cd core/slm-runtime && cargo test --release --test grounding -- --ignored)   # with the real model
python3 tools/verify_receipt.py RECEIPT.json            # check an exported learning receipt
python3 labs/verify_labs.py             # solves all labs with the real tools
```

Training: `slm/colab_train.ipynb`, with the bundle from `python3 slm/bundle.py`.

## Limits

- **Safety:** proot is not a security sandbox. The labs are scoped to `/root/labs` and their
  services listen only on 127.0.0.1.
- **Android restrictions** on unrooted phones: no raw sockets, no live capture, no ports below
  1024. The labs and the coach take this into account.
- **The model** is small and domain-specific. Outside its documents it can be wrong, which is
  why the grounding check exists.
- **The receipt** proves integrity (no change after export), not identity: it has no signature.
- **Not built yet:** accounts, leaderboards, online lab packs, and a production deployment of the Hosted AI gateway.
- **Online AI** (BYOK/Hosted) answers are labelled "not verified by MOBSEC"; the model is the provider's, not ours.
- **Testing on hardware:** the app and its Linux environment run on arm64 and x86_64 Android.
  The full QA round (Dec 19, 2026) ran the release APK on an Android 14 emulator (x86_64): all
  50 labs solved inside the app's own Linux, the coach used with the network off, receipts
  exported and verified. Reports: [`reports/mobsec-qa/`](reports/mobsec-qa/EXECUTIVE_SUMMARY.md).
  On a real arm64 phone (Redmi, Android 15): linux-01 in the terminal and the coach's tool
  install; the lab-service fix of 1.0.1 has not yet been run on the phone.
- **Coach fallbacks:** when the knowledge base has no document on a topic, the documentation
  or facts shown instead are often off-target (labelled as uncertain, but unhelpful).

MIT licence. MobCode's third-party components keep their licences (proot: GPL-2.0).
