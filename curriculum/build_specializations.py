#!/usr/bin/env python3
"""Writes curriculum/specializations.json: the internal taxonomy of MOBSEC's professional
specializations (never shown inside unguided cases). Run tools/render_curriculum_map.py after.

Environment codes:
  android     runs in the Android app itself (Flutter UI, no Linux)
  alpine      runs in the app's Alpine Linux (proot) on the phone
  emulator    needs an Android emulator or a second test app on the device
  static      static artifact analysis (files only, nothing executed)
  synthetic   synthetic simulation (generated logs, telemetry, cloud or network descriptions)
  isolated    needs a specialised isolated environment (VMs, a lab network, a cluster)
  external    an optional external lab the learner is authorised to use
Status (computed from the stages): implemented = every stage has real lessons or labs; partial = some
stages do; planned = none do.
"""
import json, os

def S(sid, name, side, status, competencies, prerequisites, existing, missing, lessons, guided, unguided, mixed,
      assessment, artifacts, envs, offline, notes=""):
    return dict(id=sid, name=name, side=side, status=status, competencies=competencies, prerequisites=prerequisites,
                existing=existing, missing=missing, lessons=lessons, guided=guided, unguided=unguided, mixed=mixed,
                assessment=assessment, artifacts=artifacts, environments=envs, offline=offline, notes=notes)

O, D = "offensive", "defensive"
SPECS = [
 S("web-api-pentest", "Web application and API penetration testing", O, "partial",
   ["map an application and its API surface", "test authentication, sessions and access control", "find and confirm injection classes", "write a vulnerability report with remediation and retest"],
   ["HTTP and web basics", "Linux command line", "scripting (python3, curl)"],
   ["web-01..web-10", "adv-03", "lessons l3-web-*"],
   ["API-specific access control (object and function level)", "rate limiting and business logic", "structured vulnerability reports", "remediation verified by retest"],
   ["API security fundamentals", "access control models", "writing a vulnerability report"],
   ["an intentionally vulnerable local API with a known flaw per exercise"], ["a local API whose flaw class is not named"],
   ["local attack followed by log review and a detection rule (purple)"],
   ["report graded on structured fields; fix verified by an automated retest against the local service"],
   ["local Python HTTP services on 127.0.0.1", "request logs", "report template"], ["alpine"], "yes: local services in the app's Linux",
   "Next priority. Only intentionally vulnerable local services on 127.0.0.1; never external targets."),
 S("mobile-app-testing", "Android and mobile application security testing", O, "partial",
   ["static review of an APK (manifest, components, storage, network config)", "local data storage review", "dynamic testing of a test app", "report and fix verification"],
   ["Linux basics", "Android app structure", "encoding vs encryption"],
   ["mob-01", "mob-02", "lesson l3-mobile"],
   ["dynamic instrumentation of a test app", "network security config and TLS pinning concepts", "insecure deep links and intents in a running app"],
   ["Android permissions and components", "secure storage", "transport security"],
   ["decoded test APKs with planted issues"], ["an app data folder or APK whose issue is not named"],
   ["app assessment followed by a fix and a verification run"],
   ["findings per OWASP MASVS area; a fix checked by re-running the test"],
   ["decoded APK trees", "test APKs built for the exercise"], ["static", "alpine", "emulator"], "static parts yes; dynamic parts need an emulator or a second test app",
   "Dynamic testing on the phone itself is limited by Android sandboxing; plan an emulator-based lab."),
 S("network-infra-pentest", "Network and infrastructure penetration testing", O, "partial",
   ["service discovery and enumeration", "protocol analysis", "credential hygiene findings", "segmentation review"],
   ["TCP/IP, ports and services", "Linux", "packet captures"],
   ["net-01..net-06", "prog-01"],
   ["multi-host networks", "routing and segmentation", "infrastructure services (DNS, SMB, LDAP) at scale"],
   ["enumeration methodology", "segmentation and trust zones"],
   ["local services on 127.0.0.1 and synthetic captures"], ["a capture or service whose weakness is not named"],
   ["intrusion in a synthetic capture followed by reconstruction (purple)"],
   ["findings tied to evidence; a reconstruction timeline"],
   ["local services", "synthetic PCAPs"], ["alpine", "synthetic", "isolated"], "single-host parts yes; multi-host networks need an isolated VM lab",
   "The phone cannot host a real multi-machine network; synthetic captures cover analysis, an isolated lab covers practice."),
 S("system-assessment", "Linux and Windows system security assessment", O, "partial",
   ["Linux privilege and configuration review", "Windows configuration and event review", "hardening recommendations"],
   ["Linux permissions and processes"],
   ["sys-01..sys-04", "linux-02", "linux-06..09"],
   ["Windows (registry, services, event logs)", "hardening baselines (CIS-style)"],
   ["Linux privilege model", "Windows security model", "configuration baselines"],
   ["Linux misconfiguration labs (existing)"], ["a system configuration export with an unnamed weakness"],
   ["a configuration finding followed by a hardening change and a check"],
   ["a hardening report checked against a baseline"],
   ["Alpine userland", "exported Windows configuration and event files"], ["alpine", "static"], "Linux yes; Windows only as exported artifacts",
   "Windows cannot run in the app; use exported, synthetic Windows artifacts and state it."),
 S("active-directory", "Active Directory security assessment", O, "planned",
   ["understand AD structure (domains, groups, ACLs, Kerberos)", "identify risky permissions and paths", "recommend tiering and remediation"],
   ["Windows security model", "authentication protocols"],
   [], ["all of it"],
   ["AD concepts", "Kerberos and NTLM", "attack-path analysis from exported data"],
   ["exported synthetic directory data to analyse"], ["a synthetic directory export with an unnamed risky path"],
   ["directory finding followed by detection of the related events (purple)"],
   ["a remediation plan for the paths found"],
   ["synthetic directory exports", "synthetic Windows event logs"], ["static", "synthetic", "isolated"], "analysis of exports yes; live practice needs an isolated Windows lab",
   "Live AD practice needs isolated Windows VMs; the app can only teach with exports."),
 S("cloud-pentest", "Cloud penetration testing (AWS, Azure, GCP concepts)", O, "planned",
   ["identity and permission review", "storage and network exposure review", "logging and detection gaps"],
   ["web basics", "identity concepts", "JSON"],
   [], ["all of it"],
   ["shared responsibility", "IAM policies", "storage exposure", "cloud audit logs"],
   ["simulated cloud configurations (JSON) with a known misconfiguration"], ["a simulated account export with an unnamed exposure"],
   ["misconfiguration discovery followed by remediation and monitoring (purple)"],
   ["cloud audit findings with remediation, checked by a policy re-evaluation"],
   ["synthetic IAM, storage and network configs", "synthetic audit logs"], ["synthetic", "static", "external"], "simulations yes; real accounts only as an optional authorised external lab",
   "Simulated configurations are not a real cloud assessment; label them as such."),
 S("container-k8s", "Container and Kubernetes security assessment", O, "partial",
   ["image and layer review", "runtime privilege review", "Kubernetes RBAC and pod security review"],
   ["Linux processes and permissions"],
   ["cont-01", "cont-02", "lesson l4-containers"],
   ["Kubernetes manifests and RBAC", "network policies", "admission control"],
   ["Kubernetes objects", "RBAC", "pod security standards"],
   ["manifests and image tarballs with planted issues"], ["a cluster export with an unnamed weakness"],
   ["finding followed by a policy that blocks it"],
   ["findings plus a policy validated against test manifests"],
   ["image tarballs", "manifests"], ["static", "alpine", "isolated"], "static review yes; a live cluster needs an isolated environment", ""),
 S("red-team", "Red team operations and adversary simulation", O, "planned",
   ["plan an engagement with rules of engagement", "map activity to ATT&CK", "report for defenders"],
   ["several offensive and defensive tracks"],
   [], ["all of it"],
   ["rules of engagement and authorisation", "ATT&CK mapping", "reporting for detection improvement"],
   ["tabletop planning exercises"], ["a scenario to plan against a fictional organisation"],
   ["simulated campaign followed by detection review (purple)"],
   ["an engagement plan and a defender-facing report"],
   ["fictional organisation dossiers", "ATT&CK matrix"], ["static", "isolated"], "planning and tabletop yes; execution only in an isolated lab",
   "Distinct from SOC work: a red team plays the adversary in authorised exercises."),
 S("vuln-research", "Vulnerability research and analysis", O, "planned",
   ["read advisories and patches", "reason about root causes", "assess severity and exploitability"],
   ["programming", "reversing basics"],
   ["adv-01"], ["patch diffing", "CVSS reasoning", "fuzzing concepts"],
   ["root-cause analysis", "severity scoring"],
   ["patch diffs of small programs"], ["a diff whose bug class is not named"],
   ["finding followed by a detection or a fix"],
   ["a written root-cause analysis and severity score"],
   ["small source programs and diffs"], ["static", "alpine"], "yes for small programs", ""),
 S("binary-exploitation", "Binary exploitation fundamentals", O, "planned",
   ["memory layout and calling conventions", "classic memory-safety bug classes", "mitigations (ASLR, NX, canaries)"],
   ["C basics", "reversing basics"],
   [], ["all of it"],
   ["memory safety", "mitigations and why they work"],
   ["toy programs built for the exercise"], ["a toy binary with an unnamed bug class"],
   ["bug found, then mitigated and verified"],
   ["explanation of the bug and of the mitigation"],
   ["purpose-built toy binaries"], ["isolated"], "limited: needs a native toolchain and debugger in an isolated environment",
   "Best taught in an isolated VM with a debugger; the phone is not a suitable target."),
 S("soc-analyst", "SOC analyst training", D, "implemented",
   ["alert triage with context", "log interpretation", "event correlation", "incident classification", "evidence gathering", "timelines", "incident reporting", "containment reasoning"],
   ["Linux basics", "reading logs"],
   ["soc-01", "soc-02", "soc-03", "soc-04", "sim-01", "logs-01..03", "lessons l3-soc, l4-soc-investigation"],
   ["shift handover and escalation practice", "case management"],
   ["l3-soc", "l4-soc-investigation"],
   ["soc-02 alert queue", "soc-03 timeline"], ["soc-04 (case)", "sim-01 (case, simulation)"],
   ["sim-01: VPN, SSH, endpoint and proxy evidence"],
   ["checkpoints, post-solve questions, report form check, detection completion code"],
   ["synthetic alerts, mail, EDR, proxy, VPN, identity logs"], ["alpine", "synthetic"], "yes",
   "A SOC is a defensive operational team; it is not a red team."),
 S("siem-log-analysis", "SIEM operations and log analysis", D, "partial",
   ["parse and normalise logs", "query and aggregate", "build timelines"],
   ["reading logs"],
   ["logs-01..03", "soc-01", "soc-03", "mix-01", "mix-02"],
   ["a SIEM query language", "normalisation schemas", "dashboards"],
   ["normalisation and schemas", "query patterns"],
   ["queries over synthetic logs"], ["an unnamed anomaly in a log set"],
   ["log analysis feeding a detection"],
   ["answers checked against the data"],
   ["synthetic logs (JSON lines, syslog)"], ["alpine", "synthetic"], "yes; not a production SIEM", ""),
 S("threat-hunting", "Threat hunting", D, "partial",
   ["form hypotheses", "baseline and stack rare values", "timing and prevalence analysis", "turn findings into detections"],
   ["log analysis", "detection basics"],
   ["det-03"], ["hypothesis-driven hunts on larger data", "hunting reports"],
   ["hunting methodology"],
   ["a guided hunt with a stated hypothesis"], ["det-03 (case)"],
   ["hunt followed by a detection rule"],
   ["finding plus a rule scored on held-out data"],
   ["synthetic proxy, DNS and process data"], ["alpine", "synthetic"], "yes", ""),
 S("detection-engineering", "Detection engineering", D, "implemented",
   ["write behaviour-based rules", "thresholds and correlation", "tune for precision", "evaluate on held-out data", "explain matches"],
   ["reading logs", "alert triage"],
   ["det-01", "det-02", "det-03", "sim-01", "labs/mdetect.py", "lesson l4-detection"],
   ["Sigma-compatible export", "multi-event correlation across sources", "detection coverage mapping"],
   ["l4-detection"],
   ["det-01 first rule"], ["det-03 (case)"], ["sim-01 rule deliverable"],
   ["completion code accepted only for an exact match on the held-out set"],
   ["mdetect", "dev and held-out JSON-lines sets"], ["alpine", "synthetic"], "yes",
   "mdetect is a teaching engine (where / count by), not Sigma or a production SIEM."),
 S("malware-analysis", "Malware static and dynamic analysis", D, "partial",
   ["static triage (strings, hashes, decoding)", "behaviour analysis", "IOC extraction"],
   ["encoding", "hashes", "Linux"],
   ["mal-01", "mal-02", "mix-01", "lesson l4-malware-triage"],
   ["dynamic analysis in a sandbox", "behaviour reports"],
   ["static vs dynamic analysis", "sandboxing"],
   ["inert training samples"], ["a sample set with an unnamed technique"],
   ["synthetic behaviour followed by IOC extraction and detection (purple)"],
   ["IOC list checked; detection scored"],
   ["inert, purpose-built samples only"], ["static", "synthetic", "isolated"], "static yes; dynamic only with inert samples or in an isolated sandbox",
   "Never real malware: samples are inert and synthetic."),
 S("reverse-engineering", "Reverse engineering", D, "partial",
   ["read code and bytecode", "recover algorithms", "document behaviour"],
   ["programming"],
   ["adv-01", "adv-02"], ["native binaries and disassembly"],
   ["reading disassembly"],
   ["small purpose-built programs"], ["an unnamed checker or format"],
   ["reversing feeding a detection"],
   ["recovered algorithm explained"],
   ["small programs"], ["alpine", "isolated"], "scripts yes; native disassembly needs more tooling", ""),
 S("advanced-forensics", "Advanced digital forensics", D, "partial",
   ["file signatures and carving", "metadata", "timelines", "chain of custody"],
   ["Linux", "file formats"],
   ["forensics-01..04", "osint-01", "mix-02"], ["filesystem timelines", "artifact parsing at scale"],
   ["evidence handling", "timeline building"],
   ["artifact sets"], ["existing forensics cases"],
   ["forensics feeding an incident report"],
   ["forensic timeline checked against the artifacts"],
   ["synthetic artifacts"], ["static", "alpine"], "yes", ""),
 S("memory-disk-forensics", "Memory and disk forensics", D, "planned",
   ["disk image analysis", "memory image analysis", "process and network artefacts from memory"],
   ["advanced forensics"],
   [], ["all of it"],
   ["disk and memory acquisition concepts"],
   ["small synthetic images"], ["an image with an unnamed artefact"],
   ["disk and memory evidence joined to logs"],
   ["findings tied to offsets and artefacts"],
   ["small synthetic disk and memory images"], ["static", "isolated"], "small images yes; realistic images exceed phone resources",
   "Realistic images are gigabytes: use small synthetic images on the phone, larger ones in an isolated lab."),
 S("incident-response", "Incident response and recovery", D, "partial",
   ["classify and scope", "contain, eradicate, recover", "report and lessons learned"],
   ["SOC triage", "investigation"],
   ["soc-01", "soc-03", "sim-01"], ["recovery planning exercises", "communication and legal aspects"],
   ["IR lifecycle"],
   ["soc-03 timeline"], ["sim-01 (case)"], ["sim-01"],
   ["incident report form check; containment reasoning in the debrief"],
   ["synthetic multi-source incidents"], ["alpine", "synthetic"], "yes", ""),
 S("cloud-defense", "Cloud security and defense", D, "planned",
   ["cloud audit log analysis", "posture review", "detections for cloud identity misuse"],
   ["log analysis", "identity concepts"],
   [], ["all of it"],
   ["cloud logging", "posture management"],
   ["synthetic cloud audit logs"], ["an unnamed misuse in audit logs"],
   ["misconfiguration discovery then monitoring (purple)"],
   ["detection scored on held-out cloud logs"],
   ["synthetic cloud audit logs and configs"], ["synthetic", "alpine"], "yes as simulation", ""),
 S("container-runtime", "Container runtime security", D, "planned",
   ["runtime event monitoring", "detecting escapes and abuse", "policy enforcement"],
   ["containers basics", "detection engineering"],
   ["cont-01", "cont-02"], ["runtime telemetry and rules"],
   ["runtime security concepts"],
   ["synthetic runtime events"], ["an unnamed runtime anomaly"],
   ["finding then a runtime rule"],
   ["rule scored on held-out events"],
   ["synthetic runtime telemetry"], ["synthetic", "alpine"], "yes as simulation", ""),
 S("threat-intel", "Threat intelligence and IOC analysis", D, "partial",
   ["IOC extraction and matching", "enrichment", "intelligence reporting"],
   ["hashes", "log analysis"],
   ["mal-02", "mix-01", "soc-02 (listed address)"], ["intelligence lifecycle", "feeds and confidence"],
   ["IOC types and their decay"],
   ["IOC matching labs"], ["an unnamed match in mixed data"],
   ["IOC extraction then detection (purple)"],
   ["IOC lists checked"],
   ["synthetic feeds"], ["alpine", "synthetic"], "yes", ""),
 S("monitoring-triage", "Security monitoring and alert triage", D, "implemented",
   ["alert triage", "false-positive reasoning", "escalation"],
   ["reading logs"],
   ["soc-02", "lesson l3-soc"], ["queue prioritisation at volume"],
   ["l3-soc"],
   ["soc-02"], ["soc-04 (case)"], ["sim-01"],
   ["triage verdicts checked"],
   ["synthetic alerts and context"], ["alpine", "synthetic"], "yes", "Covered by the SOC analyst track."),
]

PURPLE = [
 dict(id="purple-web", name="Web attack, then log investigation and a detection rule", status="planned",
      parts=["web-api-pentest", "siem-log-analysis", "detection-engineering"], environments=["alpine"],
      notes="The learner's own requests to a local vulnerable service become the logs they investigate and detect."),
 dict(id="purple-cloud", name="Cloud misconfiguration, then remediation and monitoring", status="planned",
      parts=["cloud-pentest", "cloud-defense"], environments=["synthetic"], notes="Simulated configuration and audit logs."),
 dict(id="purple-malware", name="Synthetic malware behaviour, then IOC extraction and detection", status="partial",
      parts=["malware-analysis", "threat-intel", "detection-engineering"], environments=["static", "synthetic"], notes="mix-01 covers the analysis half."),
 dict(id="purple-network", name="Network intrusion, then packet analysis and incident reconstruction", status="planned",
      parts=["network-infra-pentest", "incident-response"], environments=["synthetic"], notes="Synthetic captures."),
 dict(id="purple-mobile", name="Mobile app assessment, then remediation and verification", status="planned",
      parts=["mobile-app-testing"], environments=["static", "emulator"], notes=""),
]

# Learning progression per specialization: entry units (shown by a solve or the placement test),
# French name, and for each stage the real lessons/labs that cover it, or planned work (text).
# A stage with no lesson or lab is planned, whatever its text says.
G, U_ = "lessons", "labs"
def st(lessons=(), labs=(), planned=""):
    return {"lessons": list(lessons), "labs": list(labs), "planned": planned}
PROGRESSION = {
 "web-api-pentest": (["web-http"], "Tests d'intrusion web et API", {
   "beginner": st(["l3-http", "l1-authz"], ["web-03", "web-05"]), "developing": st(["l3-enum", "l3-cookies"], ["web-01", "web-02", "web-04"]),
   "intermediate": st(["l2-sqli"], ["web-06", "web-07", "web-08", "web-10", "logs-02"]), "advanced": st(["l5-web-auth-flaws"], ["web-09"]),
   "professional": st(["l5-web-chaining"], ["adv-03"], "an API engagement simulation with a report graded on fields and a fix verified by retest")}),
 "mobile-app-testing": (["linux-basics", "crypto-encoding"], "Tests de sécurité des applications mobiles", {
   "beginner": st(["l3-mobile"], ["mb-01"]), "developing": st(["l4-mobile-components"], ["mb-02", "mob-01"]), "intermediate": st(["l4-mobile-auth-api"], ["mb-03"]),
   "advanced": st(["l5-mobile-attack-surface"], ["mob-02"]), "professional": st(["l5-mobile-assessment"], ["mb-04"], "dynamic testing of a running app needs an emulator and a vendor test build; MOBSEC uses decoded files and device logs")}),
 "network-infra-pentest": (["net-basics"], "Tests d'intrusion réseau et infrastructure", {
   "beginner": st(["l1-ports", "l1-dns"], ["net-03"]), "developing": st(["l4-traffic"], ["net-04"]), "intermediate": st(["l4-net-methodology"], ["net-02", "net-05", "prog-01"]),
   "advanced": st(["l5-net-segmentation"], ["net-01", "net-06", "nw-01"]), "professional": st(["l5-net-assessment"], ["nw-02"], "multi-host live testing needs an isolated lab network; the professional stage uses synthetic evidence")}),
 "system-assessment": (["linux-permissions", "linux-processes"], "Évaluation de la sécurité Linux et Windows", {
   "beginner": st(["l0-permissions", "l0-processes"], ["linux-02", "linux-07"]), "developing": st(["l3-linux-privilege"], ["sys-01", "sys-04"]),
   "intermediate": st(["l4-sys-baselines"], ["sys-02", "sys-03", "linux-08", "linux-09"]), "advanced": st(["l5-sys-hardening"], ["sy-01"]),
   "professional": st(["l5-sys-assessment"], ["sy-02"], "Windows systems only as exported artefacts; a live audit needs an isolated VM")}),
 "active-directory": (["security-principles", "linux-permissions"], "Évaluation d'Active Directory", {
   "beginner": st(["l3-ad"], ["ad-01"]), "developing": st(["l4-ad-acl"], ["ad-02"]), "intermediate": st(["l4-ad-auth"], ["ad-03"]),
   "advanced": st(["l5-ad-paths"], ["ad-04"]), "professional": st(["l5-ad-defense"], ["ad-05"], "practice on a live domain needs an isolated Windows lab")}),
 "cloud-pentest": (["security-principles", "web-http"], "Tests d'intrusion cloud", {
   "beginner": st(["l3-cloud"], ["cloud-01"]), "developing": st(["l4-cloud-iam"], ["cl-02"]), "intermediate": st(["l4-cloud-network"], ["cl-03"]),
   "advanced": st(["l5-cloud-review"], ["cl-04"]), "professional": st(["l5-cloud-purple"], ["cl-05"], "a real account assessment needs an authorised, isolated account")}),
 "container-k8s": (["linux-permissions", "linux-processes"], "Évaluation des conteneurs et de Kubernetes", {
   "beginner": st(["l4-containers", "l3-k8s-basics"], ["k8-01"]), "developing": st(["l4-k8s-config"], ["k8-02", "cont-01"]), "intermediate": st(["l5-k8s-rbac-netpol"], ["k8-03"]),
   "advanced": st(["l5-k8s-attack-surface"], ["cont-02", "k8-04"]), "professional": st(["l5-k8s-assessment"], ["k8-05"], "static configuration review only: a live cluster needs an isolated lab")}),
 "red-team": (["security-principles", "soc-monitoring"], "Opérations red team et simulation d'adversaire", {
   "beginner": st(["l3-redteam", "l0-safety"], ["rt-01"]), "developing": st(planned="writing rules of engagement for a fictional company"), "intermediate": st(planned="planning a campaign mapped to ATT&CK, reviewed against detections"),
   "advanced": st(planned="tabletop exercise with defender questions"), "professional": st(planned="execution only in an isolated lab, with a defender-facing report")}),
 "vuln-research": (["net-programming"], "Recherche et analyse de vulnérabilités", {
   "beginner": st(["l3-vulnresearch"], ["vr-01"]), "developing": st(planned="severity scoring of several patches"), "intermediate": st(planned="finding the same bug pattern in sibling functions"),
   "advanced": st(planned="unguided patch whose bug class is not named"), "professional": st(planned="written root-cause analysis and advisory")}),
 "binary-exploitation": (["vulnresearch-foundations"], "Fondamentaux de l'exploitation binaire", {
   "beginner": st(["l3-memory-safety"], ["bx-01"]), "developing": st(planned="stack layout exercises on diagrams"), "intermediate": st(planned="purpose-built programs in an isolated VM with a debugger"),
   "advanced": st(planned="mitigation bypass concepts, isolated VM"), "professional": st(planned="bug report with mitigation analysis")}),
 "soc-analyst": (["logs-analysis"], "Analyste SOC", {
   "beginner": st(["l2-logs"], ["logs-g1", "logs-01"]), "developing": st(["l3-soc"], ["soc-02"]), "intermediate": st(["l4-soc-investigation"], ["soc-03", "soc-01", "logs-03"]),
   "advanced": st(["l5-soc-casework"], ["soc-04"]), "professional": st(["l5-soc-shift"], ["sim-01"])}),
 "siem-log-analysis": (["logs-analysis"], "Exploitation SIEM et analyse de journaux", {
   "beginner": st(["l2-logs"], ["logs-g1", "logs-01"]), "developing": st(["l2-sqli"], ["logs-02"]), "intermediate": st(["l4-soc-investigation"], ["soc-03", "logs-03"]),
   "advanced": st(["l5-forensic-timeline"], ["mix-02"]), "professional": st(planned="queries in a real SIEM query language on a larger dataset")}),
 "threat-hunting": (["soc-monitoring"], "Chasse aux menaces", {
   "beginner": st(["l3-hunting"], ["th-01"]), "developing": st(["l4-hunting-stacking"], ["th-02"]), "intermediate": st(["l4-hunting-timing"], ["th-03"]),
   "advanced": st(["l5-hunting-repeatable"], ["det-03"]), "professional": st(["l5-hunt-report"], ["th-04"])}),
 "detection-engineering": (["logs-analysis"], "Ingénierie de détection", {
   "beginner": st(["l4-detection"], ["det-01"]), "developing": st(["l4-detection-tuning"], ["det-02"]), "intermediate": st(["l4-cloud-defense", "l4-container-runtime"], ["cdef-01", "crt-01"]),
   "advanced": st(["l5-hunting-repeatable"], ["det-03"]), "professional": st(["l5-detection-lifecycle"], ["sim-01"])}),
 "malware-analysis": (["crypto-encoding", "crypto-hashes"], "Analyse de logiciels malveillants", {
   "beginner": st(["l4-malware-triage"], ["ma-01"]), "developing": st(["l4-malware-formats"], ["mal-01"]), "intermediate": st(["l5-malware-behaviour"], ["ma-02"]),
   "advanced": st(["l5-malware-obfuscation"], ["mal-02", "ma-03"]), "professional": st(["l5-malware-report"], ["mix-01", "mx-ir1"])}),
 "reverse-engineering": (["net-programming", "crypto-ciphers"], "Rétro-ingénierie", {
   "beginner": st(["l3-re-binaries", "l5-reversing"], ["re-01"]), "developing": st(["l4-re-disassembly"], ["re-02"]),
   "intermediate": st(["l5-re-dataflow"], ["re-03"]), "advanced": st(["l5-re-diffing"], ["adv-01", "adv-02", "re-04"]), "professional": st(["l5-re-report"], ["re-05"])}),
 "advanced-forensics": (["linux-basics"], "Investigation numérique avancée", {
   "beginner": st(["l0-archives"], ["fx-g1", "linux-05"]), "developing": st(["l2-osint-metadata"], ["osint-01"]), "intermediate": st(["l6-files"], ["forensics-03"]),
   "advanced": st(["l5-forensics-carving"], ["forensics-01", "forensics-02", "forensics-04"]), "professional": st(["l5-forensic-timeline"], ["mix-02"])}),
 "memory-disk-forensics": (["linux-processes", "forensics-files"], "Investigation mémoire et disque", {
   "beginner": st(["l3-fs-timeline"], ["fd-01"]), "developing": st(["l4-memdisk", "l4-disk-artifacts"], ["md-01", "fd-02"]), "intermediate": st(["l5-mem-disk-correlation"], ["fd-03"]),
   "advanced": st(["l5-forensic-validation"], ["fd-04"]), "professional": st(["l5-forensic-report"], ["fd-05"])}),
 "incident-response": (["soc-monitoring"], "Réponse à incident et reprise", {
   "beginner": st(["l4-ir"], ["soc-02"]), "developing": st(["l4-soc-investigation"], ["soc-03"]), "intermediate": st(["l4-ir-scoping"], ["ir-01"]),
   "advanced": st(["l5-soc-casework"], ["soc-01", "soc-04", "mixf-03"]), "professional": st(["l5-soc-shift", "l5-ir-response-plan"], ["sim-01", "mx-ir1"])}),
 "cloud-defense": (["cloud-foundations", "soc-monitoring"], "Sécurité et défense du cloud", {
   "beginner": st(["l3-cloud"], ["cloud-01"]), "developing": st(["l4-cloud-defense"], ["cdef-01"]), "intermediate": st(["l4-cloud-identity-threats"], ["cd-02"]),
   "advanced": st(["l5-cloud-detection"], ["cd-03"]), "professional": st(["l5-cloud-purple"], ["cl-05"])}),
 "container-runtime": (["containers", "soc-monitoring"], "Sécurité des conteneurs à l'exécution", {
   "beginner": st(["l4-containers", "l4-container-runtime"]), "developing": st([], ["crt-01"]), "intermediate": st(planned="network and file events from containers"),
   "advanced": st(planned="unguided runtime anomaly case"), "professional": st(planned="runtime policy evaluated on held-out events")}),
 "threat-intel": (["crypto-hashes", "logs-analysis"], "Renseignement sur les menaces et IOC", {
   "beginner": st(["l1-hashes", "l4-malware-triage"], ["crypto-02"]), "developing": st(planned="IOC types, confidence and decay"), "intermediate": st([], ["soc-02"]),
   "advanced": st([], ["mal-02"]), "professional": st([], ["mix-01"])}),
 "monitoring-triage": (["logs-analysis"], "Surveillance et tri des alertes", {
   "beginner": st(["l3-soc"], ["soc-02"]), "developing": st(planned="triage at volume: a larger queue with enrichment and prioritisation"), "intermediate": st(["l4-soc-investigation"], ["soc-03"]),
   "advanced": st(["l5-soc-casework"], ["soc-04"]), "professional": st(["l5-soc-shift"], ["sim-01"])}),
}
STAGES = ["beginner", "developing", "intermediate", "advanced", "professional"]
for sp in SPECS:
    entry, fr, stages = PROGRESSION[sp["id"]]
    sp["entry"], sp["name_fr"], sp["stages"] = entry, fr, {k: stages[k] for k in STAGES}
    # A stage is complete only with a lesson that teaches it AND a practical activity.
    for k in STAGES:
        miss = [w for w, have in (("lesson", stages[k]["lessons"]), ("practice", stages[k]["labs"])) if not have]
        stages[k]["missing"] = miss
    complete = [k for k in STAGES if not stages[k]["missing"]]
    started = [k for k in STAGES if stages[k]["lessons"] or stages[k]["labs"]]
    sp["status"] = "implemented" if len(complete) == 5 else ("partial" if started else "planned")

ORDER = ["web-api-pentest", "mobile-app-testing", "network-infra-pentest", "cloud-pentest", "malware-analysis", "advanced-forensics", "red-team"]

out = {"version": 1, "environments": ["android", "alpine", "emulator", "static", "synthetic", "isolated", "external"],
       "specializations": SPECS, "purple": PURPLE, "next": ORDER}
assert len(SPECS) == 23, len(SPECS)
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "specializations.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
# The app's copy: what the roadmap screen needs (no taxonomy text is shown inside unguided cases).
cur_path = os.path.join(HERE, "..", "app", "assets", "mobsec", "curriculum.json")
cur = json.load(open(cur_path, encoding="utf-8"))
cur["specializations"] = [{"id": s["id"], "side": s["side"], "status": s["status"], "name": {"en": s["name"], "fr": s["name_fr"]},
                           "entry": s["entry"], "environments": s["environments"], "stages": s["stages"]} for s in SPECS]
with open(cur_path, "w", encoding="utf-8") as f:
    f.write(json.dumps(cur, ensure_ascii=False, indent=1) + "\n")
print(f"{len(SPECS)} specializations, {len(PURPLE)} purple scenarios")
