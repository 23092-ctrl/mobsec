# Batch 5: malware analysis, reverse engineering, memory/disk forensics, incident response

Hand-written companion to the generated `MOBSEC_SPECIALIZATION_LEARNING_PATHS.md` (stage-by-stage
lists) and `MOBSEC_CURRICULUM_IMPLEMENTATION_STATUS.md` (tests). Builder: `labs/spec_labs6.py`.

## Environment labels

| Label | Meaning in this batch |
|---|---|
| static | inert files read, never run: "samples" are random bytes with embedded text, or scripts whose decoded final stage only prints a sentence |
| compiled, read-only | harmless C programs compiled on the build machine for x86-64 (gcc -O0, no PIE), shipped with objdump listings made at build time; on an arm64 phone they are inspected with file/readelf/strings and the listings, not run |
| synthetic | text in the style of forensic and security tools (bodyfile, pslist, netscan, sandbox reports, EDR, proxy, auth logs). No disk or memory image is included, and nothing claims to be a real acquisition |

No sample can execute, persist, hide or contact anything; every host is under `.example.invalid` or a documentation address range.

## Malware analysis

| Stage | Lesson | Practice | What is assessed |
|---|---|---|---|
| Beginner | l4-malware-triage | ma-01 (guided, L3) | hash, strings, indicator match; a near-miss hash in the feed must not count |
| Developing | l4-malware-formats | mal-01 | formats, imports, strings, decoding to files |
| Intermediate | l5-malware-behaviour | ma-02 (semi-guided, L5) | synthetic sandbox report correlated with a base64 JSON configuration extracted statically; fallback server not seen in the run |
| Advanced | l5-malware-obfuscation | mal-02, ma-03 (case, L7) | base64 → gzip → reversed → XOR layers peeled without execution; decoded host matched to the timeline |
| Professional | l5-malware-report | mix-01, mx-ir1 | analysis inside an incident; detection and response recommendations |

## Reverse engineering

| Stage | Lesson | Practice | What is assessed |
|---|---|---|---|
| Beginner | l3-re-binaries, l5-reversing | re-01 (guided, L3) | ELF header, symbols, strings; which program function main calls |
| Developing | l4-re-disassembly | re-02 (semi-guided, L4) | prologue, loop, compiler strength reduction (shl/sub = ×31), 16-bit mask; value computed by hand |
| Intermediate | l5-re-dataflow | re-03 (semi-guided, L5) | Python bytecode branches and their order, checked against observed input/output pairs |
| Advanced | l5-re-diffing | adv-01, adv-02, re-04 (case, L7) | two builds compared; the new bound (cmp 0x30 / jbe) stated precisely |
| Professional | l5-re-report | re-05 (case, simulation, L7) | call graph from main, payload assembly, destination and interval; undeclared collection reported against the datasheet |

crypto-03/04 were dropped from this path: they assess ciphers, not disassembly, and lowered the difficulty order.

## Memory and disk forensics

| Stage | Lesson | Practice | What is assessed |
|---|---|---|---|
| Beginner | l3-fs-timeline | fd-01 (guided, L3) | mtime/atime/ctime/crtime meaning; first file born after a login |
| Developing | l4-memdisk, l4-disk-artifacts | md-01, fd-02 (semi-guided, L5) | deleted inodes, carved blocks attributed with evidence, one block left unattributed |
| Intermediate | l5-mem-disk-correlation | fd-03 (semi-guided, L6) | connection → PID → PPID chain → per-connection sshd → auth log; the other session of the same user excluded |
| Advanced | l5-forensic-validation | fd-04 (case, L7) | a back-dated mtime contradicted by birth time, ctime, journal and memory |
| Professional | l5-forensic-report | fd-05 (case, mixed simulation, L7) | login-to-upload chain across disk, memory, proxy and auth; evidence referenced by hash; confidence and limits |

## Incident response

| Stage | Lesson | Practice | What is assessed |
|---|---|---|---|
| Intermediate (new) | l4-ir-scoping | ir-01 (semi-guided, L5) | scope from the indicator, exposed account followed across hosts, unrelated logon excluded |
| Professional (added) | l5-ir-response-plan | sim-01, mx-ir1 | response correctness and order, not report headings (below) |

## Cross-specialization investigation: mx-ir1 "Thursday's alert"

Unguided, mixed, professional simulation, level 7, ~60 min. Evidence: an EDR alert, auth log, an inert
`updater.bin` with a static-analysis excerpt showing its config routine (XOR 0x5c after a `CFG1` marker),
memory pslist/netscan, a disk timeline (download, run, archive created then deleted), a proxy log with the
upload, and a helpdesk note that is wrong ("probably fine").

- Checkpoints: C2 host from the decoded configuration; second machine and account (`FS-02_tobi`); bytes uploaded.
- Deliverables: `incident_report.md` (form check: summary, timeline, supported vs uncertain, scope and
  impact, response) and `response_plan.txt` checked by `actions_check.py`. The checker requires six
  actions (isolate powered on, capture memory, reset the account, block the C2, review the file
  server and notify its data owner, fleet-wide hunt). It rejects four harmful actions (power-off,
  delete before hashing, company-wide lockout, blind restore) and checks the order: memory before
  reimage. The flag is a code printed only for a sound plan. Uploading to a public scanner is left as
  a judgement call.
- Unguided: no category, steps or tool names before the solve (case leak test, EN and FR); hints
  stay general; the debrief appears only after the reflection questions.

## Limits

- Disassembly is x86-64 and pre-generated: the phone cannot run these binaries. objdump in the app
  can read them, but the lab does not rely on it.
- Memory and disk work uses tool-style text, not images. Real acquisition and Volatility or
  forensic-suite work belong in an isolated lab, as each lesson says.
- The report form checks catch missing sections, not quality. Quality is assessed by the
  checkpoints, the plan checker and the reflection questions.
