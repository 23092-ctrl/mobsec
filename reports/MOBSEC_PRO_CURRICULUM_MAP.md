# MOBSEC professional curriculum map

Generated from `curriculum/specializations.json` (internal taxonomy, never shown inside unguided cases) by `tools/render_curriculum_map.py`. Status: **implemented** = complete track units, tested; **partial** = some labs or lessons exist; **planned** = mapped only.

Environment codes: `android` Android app; `alpine` app's Alpine Linux; `emulator` emulator / test app; `static` static artifacts; `synthetic` synthetic simulation; `isolated` isolated lab needed; `external` optional external lab.

Simulations and synthetic data teach the reasoning and the tools; they are **not** equivalent to an assessment of a real enterprise. Offensive practice uses only intentionally vulnerable local services or isolated, authorised labs.

## Overview

| Specialization | Side | Status | Environments | Offline on the phone |
|---|---|---|---|---|
| Web application and API penetration testing | offensive | implemented | `alpine` | yes: local services in the app's Linux |
| Android and mobile application security testing | offensive | implemented | `static`, `alpine`, `emulator` | static parts yes; dynamic parts need an emulator or a second test app |
| Network and infrastructure penetration testing | offensive | implemented | `alpine`, `synthetic`, `isolated` | single-host parts yes; multi-host networks need an isolated VM lab |
| Linux and Windows system security assessment | offensive | implemented | `alpine`, `static` | Linux yes; Windows only as exported artifacts |
| Active Directory security assessment | offensive | implemented | `static`, `synthetic`, `isolated` | analysis of exports yes; live practice needs an isolated Windows lab |
| Cloud penetration testing (AWS, Azure, GCP concepts) | offensive | implemented | `synthetic`, `static`, `external` | simulations yes; real accounts only as an optional authorised external lab |
| Container and Kubernetes security assessment | offensive | implemented | `static`, `alpine`, `isolated` | static review yes; a live cluster needs an isolated environment |
| Red team operations and adversary simulation | offensive | implemented | `static`, `isolated` | planning and tabletop yes; execution only in an isolated lab |
| Vulnerability research and analysis | offensive | implemented | `static`, `alpine` | yes for small programs |
| Binary exploitation fundamentals | offensive | implemented | `isolated` | limited: needs a native toolchain and debugger in an isolated environment |
| SOC analyst training | defensive | implemented | `alpine`, `synthetic` | yes |
| SIEM operations and log analysis | defensive | implemented | `alpine`, `synthetic` | yes; not a production SIEM |
| Threat hunting | defensive | implemented | `alpine`, `synthetic` | yes |
| Detection engineering | defensive | implemented | `alpine`, `synthetic` | yes |
| Malware static and dynamic analysis | defensive | implemented | `static`, `synthetic`, `isolated` | static yes; dynamic only with inert samples or in an isolated sandbox |
| Reverse engineering | defensive | implemented | `alpine`, `isolated` | scripts yes; native disassembly needs more tooling |
| Advanced digital forensics | defensive | implemented | `static`, `alpine` | yes |
| Memory and disk forensics | defensive | implemented | `static`, `isolated` | small images yes; realistic images exceed phone resources |
| Incident response and recovery | defensive | implemented | `alpine`, `synthetic` | yes |
| Cloud security and defense | defensive | implemented | `synthetic`, `alpine` | yes as simulation |
| Container runtime security | defensive | implemented | `synthetic`, `alpine` | yes as simulation |
| Threat intelligence and IOC analysis | defensive | implemented | `alpine`, `synthetic` | yes |
| Security monitoring and alert triage | defensive | implemented | `alpine`, `synthetic` | yes |

Implemented 23, partial 0, planned 0 (of 23).

## Purple team and integrated scenarios

| Scenario | Status | Combines | Environments | Note |
|---|---|---|---|---|
| Web attack, then log investigation and a detection rule | planned | web-api-pentest, siem-log-analysis, detection-engineering | alpine | The learner's own requests to a local vulnerable service become the logs they investigate and detect. |
| Cloud misconfiguration, then remediation and monitoring | planned | cloud-pentest, cloud-defense | synthetic | Simulated configuration and audit logs. |
| Synthetic malware behaviour, then IOC extraction and detection | partial | malware-analysis, threat-intel, detection-engineering | static, synthetic | mix-01 covers the analysis half. |
| Network intrusion, then packet analysis and incident reconstruction | planned | network-infra-pentest, incident-response | synthetic | Synthetic captures. |
| Mobile app assessment, then remediation and verification | planned | mobile-app-testing | static, emulator |  |

## Next implementation order

After the SOC analyst and detection engineering tracks:

1. Web application and API penetration testing
2. Android and mobile application security testing
3. Network and infrastructure penetration testing
4. Cloud penetration testing (AWS, Azure, GCP concepts)
5. Malware static and dynamic analysis
6. Advanced digital forensics
7. Red team operations and adversary simulation

Purple scenarios follow once both their offensive and defensive halves exist.

## Offensive specializations

### Web application and API penetration testing (implemented)

- **Competencies:** map an application and its API surface; test authentication, sessions and access control; find and confirm injection classes; write a vulnerability report with remediation and retest
- **Prerequisites:** HTTP and web basics; Linux command line; scripting (python3, curl)
- **Existing MOBSEC content:** web-01..web-10; adv-03; lessons l3-web-*
- **Missing:** API-specific access control (object and function level); rate limiting and business logic; structured vulnerability reports; remediation verified by retest
- **Lessons:** API security fundamentals; access control models; writing a vulnerability report
- **Guided:** an intentionally vulnerable local API with a known flaw per exercise
- **Unguided:** a local API whose flaw class is not named
- **Mixed:** local attack followed by log review and a detection rule (purple)
- **Assessment:** report graded on structured fields; fix verified by an automated retest against the local service
- **Artifacts and tools:** local Python HTTP services on 127.0.0.1; request logs; report template
- **Environment:** app's Alpine Linux. Offline: yes: local services in the app's Linux.
- **Note:** Next priority. Only intentionally vulnerable local services on 127.0.0.1; never external targets.

### Android and mobile application security testing (implemented)

- **Competencies:** static review of an APK (manifest, components, storage, network config); local data storage review; dynamic testing of a test app; report and fix verification
- **Prerequisites:** Linux basics; Android app structure; encoding vs encryption
- **Existing MOBSEC content:** mob-01; mob-02; lesson l3-mobile
- **Missing:** dynamic instrumentation of a test app; network security config and TLS pinning concepts; insecure deep links and intents in a running app
- **Lessons:** Android permissions and components; secure storage; transport security
- **Guided:** decoded test APKs with planted issues
- **Unguided:** an app data folder or APK whose issue is not named
- **Mixed:** app assessment followed by a fix and a verification run
- **Assessment:** findings per OWASP MASVS area; a fix checked by re-running the test
- **Artifacts and tools:** decoded APK trees; test APKs built for the exercise
- **Environment:** static artifacts, app's Alpine Linux, emulator / test app. Offline: static parts yes; dynamic parts need an emulator or a second test app.
- **Note:** Dynamic testing on the phone itself is limited by Android sandboxing; plan an emulator-based lab.

### Network and infrastructure penetration testing (implemented)

- **Competencies:** service discovery and enumeration; protocol analysis; credential hygiene findings; segmentation review
- **Prerequisites:** TCP/IP, ports and services; Linux; packet captures
- **Existing MOBSEC content:** net-01..net-06; prog-01
- **Missing:** multi-host networks; routing and segmentation; infrastructure services (DNS, SMB, LDAP) at scale
- **Lessons:** enumeration methodology; segmentation and trust zones
- **Guided:** local services on 127.0.0.1 and synthetic captures
- **Unguided:** a capture or service whose weakness is not named
- **Mixed:** intrusion in a synthetic capture followed by reconstruction (purple)
- **Assessment:** findings tied to evidence; a reconstruction timeline
- **Artifacts and tools:** local services; synthetic PCAPs
- **Environment:** app's Alpine Linux, synthetic simulation, isolated lab needed. Offline: single-host parts yes; multi-host networks need an isolated VM lab.
- **Note:** The phone cannot host a real multi-machine network; synthetic captures cover analysis, an isolated lab covers practice.

### Linux and Windows system security assessment (implemented)

- **Competencies:** Linux privilege and configuration review; Windows configuration and event review; hardening recommendations
- **Prerequisites:** Linux permissions and processes
- **Existing MOBSEC content:** sys-01..sys-04; linux-02; linux-06..09
- **Missing:** Windows (registry, services, event logs); hardening baselines (CIS-style)
- **Lessons:** Linux privilege model; Windows security model; configuration baselines
- **Guided:** Linux misconfiguration labs (existing)
- **Unguided:** a system configuration export with an unnamed weakness
- **Mixed:** a configuration finding followed by a hardening change and a check
- **Assessment:** a hardening report checked against a baseline
- **Artifacts and tools:** Alpine userland; exported Windows configuration and event files
- **Environment:** app's Alpine Linux, static artifacts. Offline: Linux yes; Windows only as exported artifacts.
- **Note:** Windows cannot run in the app; use exported, synthetic Windows artifacts and state it.

### Active Directory security assessment (implemented)

- **Competencies:** understand AD structure (domains, groups, ACLs, Kerberos); identify risky permissions and paths; recommend tiering and remediation
- **Prerequisites:** Windows security model; authentication protocols
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** AD concepts; Kerberos and NTLM; attack-path analysis from exported data
- **Guided:** exported synthetic directory data to analyse
- **Unguided:** a synthetic directory export with an unnamed risky path
- **Mixed:** directory finding followed by detection of the related events (purple)
- **Assessment:** a remediation plan for the paths found
- **Artifacts and tools:** synthetic directory exports; synthetic Windows event logs
- **Environment:** static artifacts, synthetic simulation, isolated lab needed. Offline: analysis of exports yes; live practice needs an isolated Windows lab.
- **Note:** Live AD practice needs isolated Windows VMs; the app can only teach with exports.

### Cloud penetration testing (AWS, Azure, GCP concepts) (implemented)

- **Competencies:** identity and permission review; storage and network exposure review; logging and detection gaps
- **Prerequisites:** web basics; identity concepts; JSON
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** shared responsibility; IAM policies; storage exposure; cloud audit logs
- **Guided:** simulated cloud configurations (JSON) with a known misconfiguration
- **Unguided:** a simulated account export with an unnamed exposure
- **Mixed:** misconfiguration discovery followed by remediation and monitoring (purple)
- **Assessment:** cloud audit findings with remediation, checked by a policy re-evaluation
- **Artifacts and tools:** synthetic IAM, storage and network configs; synthetic audit logs
- **Environment:** synthetic simulation, static artifacts, optional external lab. Offline: simulations yes; real accounts only as an optional authorised external lab.
- **Note:** Simulated configurations are not a real cloud assessment; label them as such.

### Container and Kubernetes security assessment (implemented)

- **Competencies:** image and layer review; runtime privilege review; Kubernetes RBAC and pod security review
- **Prerequisites:** Linux processes and permissions
- **Existing MOBSEC content:** cont-01; cont-02; lesson l4-containers
- **Missing:** Kubernetes manifests and RBAC; network policies; admission control
- **Lessons:** Kubernetes objects; RBAC; pod security standards
- **Guided:** manifests and image tarballs with planted issues
- **Unguided:** a cluster export with an unnamed weakness
- **Mixed:** finding followed by a policy that blocks it
- **Assessment:** findings plus a policy validated against test manifests
- **Artifacts and tools:** image tarballs; manifests
- **Environment:** static artifacts, app's Alpine Linux, isolated lab needed. Offline: static review yes; a live cluster needs an isolated environment.

### Red team operations and adversary simulation (implemented)

- **Competencies:** plan an engagement with rules of engagement; map activity to ATT&CK; report for defenders
- **Prerequisites:** several offensive and defensive tracks
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** rules of engagement and authorisation; ATT&CK mapping; reporting for detection improvement
- **Guided:** tabletop planning exercises
- **Unguided:** a scenario to plan against a fictional organisation
- **Mixed:** simulated campaign followed by detection review (purple)
- **Assessment:** an engagement plan and a defender-facing report
- **Artifacts and tools:** fictional organisation dossiers; ATT&CK matrix
- **Environment:** static artifacts, isolated lab needed. Offline: planning and tabletop yes; execution only in an isolated lab.
- **Note:** Distinct from SOC work: a red team plays the adversary in authorised exercises.

### Vulnerability research and analysis (implemented)

- **Competencies:** read advisories and patches; reason about root causes; assess severity and exploitability
- **Prerequisites:** programming; reversing basics
- **Existing MOBSEC content:** adv-01
- **Missing:** patch diffing; CVSS reasoning; fuzzing concepts
- **Lessons:** root-cause analysis; severity scoring
- **Guided:** patch diffs of small programs
- **Unguided:** a diff whose bug class is not named
- **Mixed:** finding followed by a detection or a fix
- **Assessment:** a written root-cause analysis and severity score
- **Artifacts and tools:** small source programs and diffs
- **Environment:** static artifacts, app's Alpine Linux. Offline: yes for small programs.

### Binary exploitation fundamentals (implemented)

- **Competencies:** memory layout and calling conventions; classic memory-safety bug classes; mitigations (ASLR, NX, canaries)
- **Prerequisites:** C basics; reversing basics
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** memory safety; mitigations and why they work
- **Guided:** toy programs built for the exercise
- **Unguided:** a toy binary with an unnamed bug class
- **Mixed:** bug found, then mitigated and verified
- **Assessment:** explanation of the bug and of the mitigation
- **Artifacts and tools:** purpose-built toy binaries
- **Environment:** isolated lab needed. Offline: limited: needs a native toolchain and debugger in an isolated environment.
- **Note:** Best taught in an isolated VM with a debugger; the phone is not a suitable target.

## Defensive specializations

### SOC analyst training (implemented)

- **Competencies:** alert triage with context; log interpretation; event correlation; incident classification; evidence gathering; timelines; incident reporting; containment reasoning
- **Prerequisites:** Linux basics; reading logs
- **Existing MOBSEC content:** soc-01; soc-02; soc-03; soc-04; sim-01; logs-01..03; lessons l3-soc, l4-soc-investigation
- **Missing:** shift handover and escalation practice; case management
- **Lessons:** l3-soc; l4-soc-investigation
- **Guided:** soc-02 alert queue; soc-03 timeline
- **Unguided:** soc-04 (case); sim-01 (case, simulation)
- **Mixed:** sim-01: VPN, SSH, endpoint and proxy evidence
- **Assessment:** checkpoints, post-solve questions, report form check, detection completion code
- **Artifacts and tools:** synthetic alerts, mail, EDR, proxy, VPN, identity logs
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.
- **Note:** A SOC is a defensive operational team; it is not a red team.

### SIEM operations and log analysis (implemented)

- **Competencies:** parse and normalise logs; query and aggregate; build timelines
- **Prerequisites:** reading logs
- **Existing MOBSEC content:** logs-01..03; soc-01; soc-03; mix-01; mix-02
- **Missing:** a SIEM query language; normalisation schemas; dashboards
- **Lessons:** normalisation and schemas; query patterns
- **Guided:** queries over synthetic logs
- **Unguided:** an unnamed anomaly in a log set
- **Mixed:** log analysis feeding a detection
- **Assessment:** answers checked against the data
- **Artifacts and tools:** synthetic logs (JSON lines, syslog)
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes; not a production SIEM.

### Threat hunting (implemented)

- **Competencies:** form hypotheses; baseline and stack rare values; timing and prevalence analysis; turn findings into detections
- **Prerequisites:** log analysis; detection basics
- **Existing MOBSEC content:** det-03
- **Missing:** hypothesis-driven hunts on larger data; hunting reports
- **Lessons:** hunting methodology
- **Guided:** a guided hunt with a stated hypothesis
- **Unguided:** det-03 (case)
- **Mixed:** hunt followed by a detection rule
- **Assessment:** finding plus a rule scored on held-out data
- **Artifacts and tools:** synthetic proxy, DNS and process data
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.

### Detection engineering (implemented)

- **Competencies:** write behaviour-based rules; thresholds and correlation; tune for precision; evaluate on held-out data; explain matches
- **Prerequisites:** reading logs; alert triage
- **Existing MOBSEC content:** det-01; det-02; det-03; sim-01; labs/mdetect.py; lesson l4-detection
- **Missing:** Sigma-compatible export; multi-event correlation across sources; detection coverage mapping
- **Lessons:** l4-detection
- **Guided:** det-01 first rule
- **Unguided:** det-03 (case)
- **Mixed:** sim-01 rule deliverable
- **Assessment:** completion code accepted only for an exact match on the held-out set
- **Artifacts and tools:** mdetect; dev and held-out JSON-lines sets
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.
- **Note:** mdetect is a teaching engine (where / count by), not Sigma or a production SIEM.

### Malware static and dynamic analysis (implemented)

- **Competencies:** static triage (strings, hashes, decoding); behaviour analysis; IOC extraction
- **Prerequisites:** encoding; hashes; Linux
- **Existing MOBSEC content:** mal-01; mal-02; mix-01; lesson l4-malware-triage
- **Missing:** dynamic analysis in a sandbox; behaviour reports
- **Lessons:** static vs dynamic analysis; sandboxing
- **Guided:** inert training samples
- **Unguided:** a sample set with an unnamed technique
- **Mixed:** synthetic behaviour followed by IOC extraction and detection (purple)
- **Assessment:** IOC list checked; detection scored
- **Artifacts and tools:** inert, purpose-built samples only
- **Environment:** static artifacts, synthetic simulation, isolated lab needed. Offline: static yes; dynamic only with inert samples or in an isolated sandbox.
- **Note:** Never real malware: samples are inert and synthetic.

### Reverse engineering (implemented)

- **Competencies:** read code and bytecode; recover algorithms; document behaviour
- **Prerequisites:** programming
- **Existing MOBSEC content:** adv-01; adv-02
- **Missing:** native binaries and disassembly
- **Lessons:** reading disassembly
- **Guided:** small purpose-built programs
- **Unguided:** an unnamed checker or format
- **Mixed:** reversing feeding a detection
- **Assessment:** recovered algorithm explained
- **Artifacts and tools:** small programs
- **Environment:** app's Alpine Linux, isolated lab needed. Offline: scripts yes; native disassembly needs more tooling.

### Advanced digital forensics (implemented)

- **Competencies:** file signatures and carving; metadata; timelines; chain of custody
- **Prerequisites:** Linux; file formats
- **Existing MOBSEC content:** forensics-01..04; osint-01; mix-02
- **Missing:** filesystem timelines; artifact parsing at scale
- **Lessons:** evidence handling; timeline building
- **Guided:** artifact sets
- **Unguided:** existing forensics cases
- **Mixed:** forensics feeding an incident report
- **Assessment:** forensic timeline checked against the artifacts
- **Artifacts and tools:** synthetic artifacts
- **Environment:** static artifacts, app's Alpine Linux. Offline: yes.

### Memory and disk forensics (implemented)

- **Competencies:** disk image analysis; memory image analysis; process and network artefacts from memory
- **Prerequisites:** advanced forensics
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** disk and memory acquisition concepts
- **Guided:** small synthetic images
- **Unguided:** an image with an unnamed artefact
- **Mixed:** disk and memory evidence joined to logs
- **Assessment:** findings tied to offsets and artefacts
- **Artifacts and tools:** small synthetic disk and memory images
- **Environment:** static artifacts, isolated lab needed. Offline: small images yes; realistic images exceed phone resources.
- **Note:** Realistic images are gigabytes: use small synthetic images on the phone, larger ones in an isolated lab.

### Incident response and recovery (implemented)

- **Competencies:** classify and scope; contain, eradicate, recover; report and lessons learned
- **Prerequisites:** SOC triage; investigation
- **Existing MOBSEC content:** soc-01; soc-03; sim-01
- **Missing:** recovery planning exercises; communication and legal aspects
- **Lessons:** IR lifecycle
- **Guided:** soc-03 timeline
- **Unguided:** sim-01 (case)
- **Mixed:** sim-01
- **Assessment:** incident report form check; containment reasoning in the debrief
- **Artifacts and tools:** synthetic multi-source incidents
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.

### Cloud security and defense (implemented)

- **Competencies:** cloud audit log analysis; posture review; detections for cloud identity misuse
- **Prerequisites:** log analysis; identity concepts
- **Existing MOBSEC content:** —
- **Missing:** all of it
- **Lessons:** cloud logging; posture management
- **Guided:** synthetic cloud audit logs
- **Unguided:** an unnamed misuse in audit logs
- **Mixed:** misconfiguration discovery then monitoring (purple)
- **Assessment:** detection scored on held-out cloud logs
- **Artifacts and tools:** synthetic cloud audit logs and configs
- **Environment:** synthetic simulation, app's Alpine Linux. Offline: yes as simulation.

### Container runtime security (implemented)

- **Competencies:** runtime event monitoring; detecting escapes and abuse; policy enforcement
- **Prerequisites:** containers basics; detection engineering
- **Existing MOBSEC content:** cont-01; cont-02
- **Missing:** runtime telemetry and rules
- **Lessons:** runtime security concepts
- **Guided:** synthetic runtime events
- **Unguided:** an unnamed runtime anomaly
- **Mixed:** finding then a runtime rule
- **Assessment:** rule scored on held-out events
- **Artifacts and tools:** synthetic runtime telemetry
- **Environment:** synthetic simulation, app's Alpine Linux. Offline: yes as simulation.

### Threat intelligence and IOC analysis (implemented)

- **Competencies:** IOC extraction and matching; enrichment; intelligence reporting
- **Prerequisites:** hashes; log analysis
- **Existing MOBSEC content:** mal-02; mix-01; soc-02 (listed address)
- **Missing:** intelligence lifecycle; feeds and confidence
- **Lessons:** IOC types and their decay
- **Guided:** IOC matching labs
- **Unguided:** an unnamed match in mixed data
- **Mixed:** IOC extraction then detection (purple)
- **Assessment:** IOC lists checked
- **Artifacts and tools:** synthetic feeds
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.

### Security monitoring and alert triage (implemented)

- **Competencies:** alert triage; false-positive reasoning; escalation
- **Prerequisites:** reading logs
- **Existing MOBSEC content:** soc-02; lesson l3-soc
- **Missing:** queue prioritisation at volume
- **Lessons:** l3-soc
- **Guided:** soc-02
- **Unguided:** soc-04 (case)
- **Mixed:** sim-01
- **Assessment:** triage verdicts checked
- **Artifacts and tools:** synthetic alerts and context
- **Environment:** app's Alpine Linux, synthetic simulation. Offline: yes.
- **Note:** Covered by the SOC analyst track.
