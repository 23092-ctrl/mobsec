# MOBSEC demo script (60–90 s)

**Status:** an edited demo (2 min 14 s, 1080p, captions, no voice) was assembled on Dec 19, 2026
from two real phone screen recordings (linux-01 solved in the terminal; the coach's hydra install),
emulator screenshots of the same build (grounding, receipt), the real output of
`tools/verify_receipt.py`, and the end-to-end numbers in `docs/model-card.md`. Each clip says where
it comes from and its speed-up. The sequence below is the script for a narrated version.

The demo shows one loop: **diagnosis → lab → sourced hint → verifiable proof**, offline.

## Preparation (before recording)

1. Install the release APK (`app/build/app/outputs/flutter-apk/app-release.apk`).
2. Open MOBSEC once **with internet**: Linux tab → install the Linux environment (one-time
   download). Toolbox → *Install the starter kit* (curl, nmap, python3, …).
3. Labs → *Install all labs*.
4. Reset progress if a clean run is wanted: Android settings → MOBSEC → clear storage, then
   redo steps 2–3 (or keep progress; the receipt will list what is solved).
5. Turn on **airplane mode**. Keep it on for the whole recording.
6. On a laptop, have the repository open in a terminal at its root, with `python3` available.
7. Screen recording: Android's built-in recorder, or `adb shell screenrecord /sdcard/demo.mp4`.

## Sequence

| Time | Screen | Action | Narration (suggested) |
|---|---|---|---|
| 0–8 s | Home | Show the airplane-mode icon, then the Home screen | "Learning security usually needs a laptop, a VPN to a lab, and internet. MOBSEC needs a phone. This one is offline." |
| 8–22 s | Coach | Type `que fait cat ?`. Then type `que fait proot ?` | "The coach is our own 7.5M-parameter model, running on the phone. Its answer is only shown as the model's if it is backed by the local documentation. Here it was not sure, so it says so and shows the documentation excerpt and the lesson." *(Point at the label: "D'après la documentation" or "MOBSEC-SLM", and at the "Open the lesson" button.)* |
| 22–28 s | Coach | Type `what tools does a lab need` | "The model remembered an old lab count from its training. That number isn't in the documentation on the phone, so the app shows the documentation instead: 50 labs." *(Seen on the emulator: the model's answer said 21; the bubble shows "From the documentation".)* |
| 28–55 s | Labs → *Find the hidden file* (linux-01) | Open terminal → `ls -la` → `find . -name '.*'` → `cat notes/.secret/.flag` → copy the flag (Copy button) → back → paste in the flag field → Submit | "A real lab in a real Linux on the phone. Hidden files start with a dot. The flag is checked offline, against a hash: the flag itself is not stored in the app." |
| 55–62 s | Profile | Show the solved lab and the skill estimate | "Progress is tracked per skill with Bayesian Knowledge Tracing; the next lab targets the weakest skill." |
| 62–75 s | Profile → *Verify* | Show the list, the SHA-256 and the QR code. Tap *Save the receipt* (or *Share*) | "The learner exports a receipt: what was solved and when, with a SHA-256 of a canonical record." |
| 75–90 s | Laptop terminal | `python3 tools/verify_receipt.py mobsec-receipt-*.json` → **VALID**. Then edit one digit of a timestamp and run again → **INVALID** | "Anyone can check it offline with a 100-line Python script. Change one byte and it fails. It proves integrity, not identity: it detects edits, it is not a certificate." |

### Getting the receipt onto the laptop

- *Share* → send to yourself, or *Save the receipt* into Downloads, then
  `adb pull /sdcard/Download/mobsec-receipt-YYYY-MM-DD.json .`

### Terminal commands

```bash
python3 tools/verify_receipt.py mobsec-receipt-2026-12-18.json      # VALID, exit 0
cp mobsec-receipt-2026-12-18.json edited.json
sed -i 's/"ts":1/"ts":2/' edited.json                                 # change one digit
python3 tools/verify_receipt.py edited.json                           # INVALID, exit 1
```

## What must be true on the device before publishing the video

Tested on an Android emulator (API 34, x86_64 build of the same code and model, airplane mode,
Dec 19, 2026): the coach answers and labels above, the lesson button, flag checking, Profile, the
Verify screen, its QR code (decoded: byte-identical to the saved file, VALID), *Save*, *Share*
and *Copy*, and the tamper command below on the saved receipt (INVALID).

On the phone (Redmi, arm64, Dec 19, 2026, screen recordings): linux-01 solved in the lab
terminal (`ls -la`, `cd .secret`, `cat .flag`, flag accepted: "Solved with no hint and no wrong
flag"), and the coach's hydra install (proposal, *Yes*, installed, `hydra` runs in the terminal).
Those recordings showed two bugs, now fixed: the lab terminal opened in `/` with a proot warning
instead of the lab's folder, and Labs said "All 0 labs are installed". Re-check both on the
phone before recording.

## Do not say

- "certified", "tamper-proof", "proof of identity": the receipt has no signature.
- Any accuracy figure not in `docs/model-card.md`.
- That MobCode's Linux environment, terminal or editor were built for this hackathon.
