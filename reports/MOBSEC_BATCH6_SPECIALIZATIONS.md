# Batch 6: SIEM / log analysis, monitoring / triage, container runtime

Hand-written companion to the generated `MOBSEC_SPECIALIZATION_LEARNING_PATHS.md` and
`MOBSEC_CURRICULUM_IMPLEMENTATION_STATUS.md`. Builder: `labs/spec_labs7.py`. Version 1.1.0+27.

## Audit before implementation (repository state at 83a6dd0 / ecac9fe)

| Specialization | Stage | Found | Verdict |
|---|---|---|---|
| SIEM / log analysis | beginner | l2-logs; logs-g1 (guided L1), logs-01 (semi L2) | meets the rule |
| | developing | l2-sqli; logs-02 (semi L2) | meets the rule, but narrow: one concept (web-log injection attempts), same level as beginner. Kept as is |
| | intermediate | l4-soc-investigation; soc-03 (L4), logs-03 (L6) | meets the rule |
| | advanced | l5-forensic-timeline; mix-02 (unguided L6, log-led mixed case) | meets the rule |
| | professional | nothing | **missing** |
| Monitoring / triage | developing | nothing | **missing** |
| | other four | l3-soc/soc-02, l4-soc-investigation/soc-03, l5-soc-casework/soc-04, l5-soc-shift/sim-01 | meet the rule |
| Container runtime | beginner | lessons l4-containers, l4-container-runtime; **no practice** | incomplete |
| | developing | crt-01 (guided L6); **no lesson** | incomplete; crt-01 is a detection-tuning lab on runtime events, which fits intermediate |
| | intermediate, advanced, professional | nothing | **missing** |

The report's "lesson only" description of container runtime was imprecise: one lab existed, but in a
stage without a lesson.

## Changes

### SIEM / log analysis: professional stage added

| Stage | Lesson | Practice | Mode, level |
|---|---|---|---|
| Beginner | l2-logs | logs-g1, logs-01 | guided L1, semi-guided L2 |
| Developing | l2-sqli | logs-02 | semi-guided L2 |
| Intermediate | l4-soc-investigation | soc-03, logs-03 | semi-guided L4, L6 |
| Advanced | l5-forensic-timeline | mix-02 | unguided L6 (case) |
| Professional | **l5-siem-operations** (new) | **sl-01** (new) "Night and day on the platform" | unguided L7, professional simulation |

sl-01 contains a day of four sources: identity provider and VPN (UTC, JSON), firewall (text in
local time with no zone marker), and proxy (UTC, with a collector outage). It also has a
source description, a labelled dev set and a held-out test set for a rule scored by mdetect, and a
shift report with a form check.

The checkpoints are:
- which source has a gap;
- the firewall's clock offset, measured from an event seen by both VPN and firewall;
- the account opened by the burst of failures.

The flag is the mdetect completion code on the held-out set. A rule that only works on the
labelled data (still alerting on the scanner or the slow service retries) gets a different code.

### Monitoring / triage: developing stage added

| Stage | Lesson | Practice | Mode, level |
|---|---|---|---|
| Beginner | l3-soc | soc-02 | guided L3 |
| Developing | **l3-triage-enrichment** (new) | **mt-01** (new) "The overnight queue" | semi-guided L4 |
| Intermediate | l4-soc-investigation | soc-03 | semi-guided L4 |
| Advanced | l5-soc-casework | soc-04 | unguided L6 (case) |
| Professional | l5-soc-shift | sim-01 | unguided L7, professional simulation |

mt-01 is a 32-alert queue with four context files: assets, users, intelligence and approved
changes. The learner deduplicates repeats, closes what the context explains, and applies written
escalation rules. Only three items qualify for escalation, and the noisiest rules are all explained.
Progression is preserved: level 3 → 4 → 4 → 6 → 7.

### Container runtime: all five stages

| Stage | Lesson | Practice | Mode, level |
|---|---|---|---|
| Beginner | **l3-oci-images** (new), l4-containers | **cr-01** (new) "What is inside an image?" | guided L3 |
| Developing | **l4-container-isolation** (new) | **cr-02** (new) "Where does isolation stop?" | semi-guided L4 |
| Intermediate | l4-container-runtime (moved from beginner) | crt-01 (moved from developing), **cr-03** (new) "Which instance is not itself?" | guided L6, semi-guided L6 |
| Advanced | **l5-container-anomalies** (new) | **cr-04** (new) "Busy day" | unguided L7 (case) |
| Professional | **l5-container-incident** (new) | **cr-05** (new) "After three o'clock" | unguided L7, professional simulation |

- **cr-01:** an OCI image layout to follow from index to manifest to config to layers. The
  learner verifies every blob against its digest: one layer was replaced after the build. This is
  distinct from cont-01 (whiteouts) and k8-01 (Dockerfile).
- **cr-02:** OCI runtime config and `/proc/<pid>/status` exports for five workloads. The learner
  decodes CapEff masks and combines namespaces, capabilities, mounts and limits. The answer needs a
  missing pid namespace plus `cap_sys_ptrace`; the decoys have one risky setting each. This is
  distinct from cont-02 (compose review).
- **cr-03:** runtime events joined with inventory, baselines and change records. Two replicas run
  the same image and only one misbehaves; a documented change explains another workload's new
  process.
- **cr-04:** cgroup-style CPU and throttling figures, process listings, flows, an egress allowlist
  and tickets. Three busy periods are explained by tickets. One is not, and it is confirmed by a
  disguised process started from `/tmp` and an egress outside the allowlist.
- **cr-05:**
  - **Evidence:** documented behaviour per service; labelled dev and held-out test runtime events; access, cluster-API audit and proxy logs.
  - **Checkpoints:** entry service, credential file read, secret reached.
  - **Deliverables:** an incident report (form check) and an allowlist policy scored by `policy_check.py`.
  - **Flag:** a hash of the exact alerted test events; no answer is stored in the lab.
  - **Held-out test:** a policy copied from dev's benign events scores perfectly on dev but alerts on 8 test events instead of 6, so it gets a different code.

## Guidance and the unguided rule

- **Visible before solving:** cr-04, cr-05 and sl-01 are presented as cases, showing a neutral
  code, a scenario title and a brief. No category, specialty, technique, steps or tool names appear
  before the solve. The case leak test checks the briefs, titles and first hints in EN and FR
  against the banned-word list plus each lab's skills, domains and tools. It caught one French word
  ("chiffres"), which was replaced.
- **File names:** they are neutral in cr-04 and cr-05 (`metrics.csv`, `flows.csv`, `ps/`,
  `baseline.md`, `policy_check.py`). The exception is sl-01, which ships `mdetect.py`: the README
  must explain how the rule is scored. The same tool already ships in sim-01, so its presence
  doesn't single out this case.
- **Lesson links:** when a lesson's practice lab is a concealed case, the app shows a visible lab
  from the same unit instead, or no button (`practiseLab` in `case_ui.dart`).

## What is real, synthetic or simulated

| Item | Nature |
|---|---|
| cr-01 image | a real OCI image layout built here; its files are inert text, and nothing is a pulled or running image |
| cr-02 state | synthetic exports in the format of the OCI runtime spec and `/proc/<pid>/status`; no runtime is involved |
| cr-03, cr-04, cr-05 events, metrics, flows | synthetic runtime telemetry generated for training, labelled as such in each README |
| mt-01, sl-01 alerts and logs | synthetic, generated deterministically |
| Commands | real tools of the app's Alpine (jq, sha256sum, BusyBox tar, awk, python3, mdetect) |

Docker, containerd, Kubernetes, root on the phone and the network are never needed. Addresses are
reserved ranges, and domains end in `.example.invalid`.

## Offline compatibility

All 7 new labs solve with airplane mode on and no network (checked with ping) inside the app's
Linux on the emulator: 7/7.

## Tests

| Where | Check | Result |
|---|---|---|
| laptop | Flutter suite | 209 passed, 5 skipped |
| laptop | host solver (all labs) | 130/130 |
| laptop | duplicate flags / lesson answer leaks / case leak test | none / none / pass (43 cases) |
| laptop | archives rebuilt twice | byte-identical |
| laptop | mdetect unit tests | pass |
| emulator (x86-64, 1.1.0+27) | new labs in the app's Linux | 7/7 (`inapp_batch6.txt`) |
| emulator | offline | 7/7 (`inapp_batch6_offline.csv`) |
| emulator | lesson commands and guided steps in BusyBox Alpine | pass after two fixes (fw01 first local hour, awk header) |
| emulator | UI | new lesson → cr-01 flag accepted; sl-01 checkpoints, flag, reflection, then debrief; cr-05 page conceals the category |
| emulator | crash buffer | empty |

Not verified on the emulator through the UI: the flag forms of cr-02, cr-03, cr-04, cr-05 and
mt-01. Their flags were verified by the in-app harness, which checks each flag against the
catalogue hash, but they were not typed into the app. Nothing was tested on the physical phone.

## Global status after this batch

- **Specializations:** 19 complete, 4 partial, 0 planned (23 in all).
- **Stages:** 99 of 115 complete; 29 lessons or labs still missing.
- **Content:** 103 lessons, 130 labs, 76 units.

Remaining gaps (L = lesson present, P = practice present, - = missing):

| Specialization | beginner | developing | intermediate | advanced | professional |
|---|---|---|---|---|---|
| Red team operations | LP | -- | -- | -- | -- |
| Vulnerability research | LP | -- | -- | -- | -- |
| Binary exploitation | LP | -- | -- | -- | -- |
| Threat intelligence | LP | -- | -P | -P | -P |
