# MOBSEC challenge coverage (67 labs)

Since 1.1.0+20: 7 defensive labs (SOC analyst, detection engineer, one professional simulation) on synthetic telemetry; 20 unguided cases in all. See `MOBSEC_PRO_TRACKS.md`.

Since build 1.1.0+19: 17 unguided labs are presented as cases (classification hidden until solved), including two mixed investigations, `mix-01` and `mix-02`; see `MOBSEC_CASES.md`. In-app run: 60/60 (`evolution-evidence/inapp_labs_60.txt`).

## New labs (built by `labs/evolution_labs.py`, deterministic archives; the 50 existing archives untouched)
| id | Title | Domain | Skill |
|---|---|---|---|
| mob-01 | Open doors in the manifest | mobile | exported components in a decoded APK |
| mob-02 | Encoded is not encrypted | mobile | secrets in shared_prefs (base64) |
| cont-01 | Deleted is not gone | containers | a secret deleted in a later image layer |
| cont-02 | Who can escape? | containers | capabilities / privileged config review |
| mal-01 | Unwrap the dropper | malware | static decoding of an inert dropper, IOC |
| mal-02 | Trust the hash, not the name | malware | hashes vs an IOC list, disguised extension |
| osint-01 | The photo talks | osint | photo metadata (GPS) → place from a gazetteer |
| osint-02 | Same person? | osint | linking accounts by reused details |

Each has objective, steps, 3 hints and a solution (EN/FR), tools, unit in the curriculum, and a lesson
(`l3-mobile`, `l4-containers`, `l4-malware-triage`, `l2-osint-metadata`).

## Safety of the content
- mal-01's payload decodes to a script that only `echo`es; the "C2" is `update-c2.example.invalid`
  (reserved TLD). mal-02's samples are random bytes and a renamed text file. No network, no destructive
  command in either archive (checked by decoding and grep). The labs never ask to run a sample.
- OSINT data is fictional (fictional accounts and places; a generated PNG with planted metadata text chunks, including GPS).
- Flags are hashed in `labs.json`; no hint contains a flag (`mobsec_catalogue_test.dart`).

## Verification
| Check | Result | Where |
|---|---|---|
| Host solver, 58/58 | PASS | `labs/verify_labs.py` |
| Inside the app's Linux on the emulator, 58/58 (new + regression of the 50) | PASS | `reports/evolution-evidence/inapp_labs_58.{txt,csv}` |
| Correct / wrong flag through the UI | PASS for mob-01 (wrong then right), mal-01 (offline) | screenshots |
| Reset through the UI | PASS for cont-01 (added file and extracted folder removed) | log in test report |
| Install all labs through the UI | PASS ("All 58 labs are installed") | |
| Each new lab's UI page, flag, reset individually | PARTIAL: 3 of 8 through the UI; all 8 solved in the app's Linux | |

Harness fix found on the way: `tools/qa/inapp_labs.py` kept a single pristine copy made on first run,
so labs installed later had none; it now copies per lab.
