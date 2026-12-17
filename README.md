# MOBSEC

**Learn cybersecurity, practise on real labs and get help from an AI coach, entirely on your
phone, offline, with no account.**

MOBSEC turns an Android phone into a cybersecurity training station:
- **Learn:** a roadmap from absolute beginner upwards, with tutorials in English and French.
- **Labs:** real hands-on labs that run inside a real Linux (Alpine) on the phone, with
  services on 127.0.0.1, and flags checked offline.
- **Coach:** **MOBSEC-SLM**, our own small language model, trained from scratch and run on the
  phone. It explains commands, errors and concepts, and checks your environment.

## What is new, and what is reused

| Part | Origin |
|---|---|
| Linux environment (Alpine under proot), terminal, code editor, workstation | **Reused** from my earlier project [MobCode](https://github.com/23092-ctrl/mobcode) (base written Oct 18–20, 2026), imported unchanged in commit `c0ba6f2` |
| Model runtime (int8 transformer in Rust) | **Adapted** from my earlier project MajorBacAI |
| MOBSEC app (Home, Learn, Labs, Coach, Profile, Toolbox), labs, lab manager, flag checking, skill model, coach bridge, MOBSEC-SLM (data, tokenizer, training, evaluation), knowledge base | **New** for SLAY HACKS (Dec 16 onwards) |

## MOBSEC-SLM, the coach

- **Architecture:** a decoder-only transformer with **7.47M parameters**, trained from random
  weights on Google Colab (T4). Own 4,096-token vocabulary, context of 384 tokens, int8 on the
  phone (7.4 MB). [Model card](docs/model-card.md).
- **What it does:** it reads the documents found by local search
  ([kb.json](slm/kb/kb.json): 167 documents on tools, commands, errors, concepts and features,
  in English and French). Then it either answers, or asks the app for one of six **read-only**
  functions ([protocol](docs/coach-protocol.md)): tool compatibility, environment status,
  installed tools, current lab, learning progress, documentation search.
- **The app, not the model, acts.** It runs the function. An installation is only *proposed*;
  it runs through Alpine's package manager after the user confirms, and the app then verifies
  that the command exists.
- **Grounding check:** before an answer is shown, the app checks that every version, size and
  package it contains appears in the function result or the documents, and that the answer
  matches a document. Otherwise the documented facts are shown, labelled "From the
  documentation". Every answer shows its source.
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
- **Run 4** trains on exactly the documents the app's search retrieves. On held-out entities:
  - correct function call: 94%;
  - invented package names: 4.7%, caught by the grounding check before display.

## Labs

21 labs, each a `.tar.gz` with its SHA-256 in `app/assets/mobsec/labs.json`. Only the **hash**
of each flag is stored, never the flag. `labs/verify_labs.py` solves every lab with the real
tools, the way a student would, and checks the flag: **21/21 solved**.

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

**Learn:** 19 lessons in English and French, from "What is cybersecurity?" to reading network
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
cd core && cargo test --workspace       # Rust tests (coach, search, parity, grounding)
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
- **Not built yet:** accounts, leaderboards and online lab packs.
- **Testing:** on-device testing on a real arm64 phone is still to be done.

MIT licence. MobCode's third-party components keep their licences (proot: GPL-2.0).
