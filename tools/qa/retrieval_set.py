#!/usr/bin/env python3
"""Labelled retrieval evaluation set for the AI Trainer (Batch 10).

Each question names the sources that would be a correct answer (lesson ids, or reference document
ids prefixed kb:). Wording deliberately differs from lesson titles: paraphrases, abbreviations,
French, English terms inside French sentences. NONE means no lesson covers the topic: the right
result is "no reliable match". Written before the Batch 10 retrieval changes and not edited to fit
them.

    python3 tools/qa/retrieval_set.py > reports/ai-trainer-b10/retrieval_set.tsv
"""
import sys

# id, specialization, lang, kind, question, acceptable sources (|)
Q = [
    ("web1", "web-api-pentest", "en", "paraphrase", "How does a server know which user is sending a request?", "l1-authz|l3-cookies|l5-web-auth-flaws"),
    ("web2", "web-api-pentest", "en", "direct", "What can an attacker do with a stolen session cookie?", "l3-cookies|l5-web-auth-flaws"),
    ("web3", "web-api-pentest", "en", "paraphrase", "How do I find pages a website does not link to?", "l3-enum"),
    ("web4", "web-api-pentest", "fr", "fr", "Comment repérer une injection SQL dans les journaux du serveur web ?", "l2-sqli"),
    ("mob1", "mobile-app-testing", "en", "paraphrase", "What is inside an APK file?", "l3-mobile"),
    ("mob2", "mobile-app-testing", "en", "direct", "Why is an exported activity risky?", "l4-mobile-components|kb:concept:exported_components"),
    ("mob3", "mobile-app-testing", "en", "paraphrase", "How does a mobile app prove to its API who the user is?", "l4-mobile-auth-api"),
    ("mob4", "mobile-app-testing", "fr", "fr", "Que contient le manifeste d'une application Android ?", "l3-mobile|l4-mobile-components|kb:concept:exported_components"),
    ("net1", "network-infra-pentest", "en", "direct", "What is the difference between an IP address and a port?", "l1-ports"),
    ("net2", "network-infra-pentest", "en", "abbrev", "How does DNS resolution work?", "l1-dns|kb:concept:dns"),
    ("net3", "network-infra-pentest", "en", "paraphrase", "How do I check which zones can talk to the database network?", "l5-net-segmentation"),
    ("net4", "network-infra-pentest", "fr", "fr", "À quoi sert la segmentation d'un réseau ?", "l5-net-segmentation"),
    ("sys1", "system-assessment", "en", "paraphrase", "How do I see who is allowed to read a file?", "l0-permissions|kb:cmd:ls|kb:cmd:chmod"),
    ("sys2", "system-assessment", "en", "abbrev", "What does the setuid bit do?", "l3-linux-privilege|kb:concept:suid"),
    ("sys3", "system-assessment", "en", "paraphrase", "What should a CIS-style checklist for a Linux server contain?", "l4-sys-baselines"),
    ("sys4", "system-assessment", "fr", "fr", "Comment durcir un serveur Linux sans casser l'accès ?", "l5-sys-hardening|l5-sys-assessment|l4-sys-baselines"),
    ("ad1", "active-directory", "en", "abbrev", "What is a domain controller in AD?", "l3-ad"),
    ("ad2", "active-directory", "en", "direct", "Which events show Kerberos ticket requests on a domain controller?", "l4-ad-auth"),
    ("ad3", "active-directory", "en", "paraphrase", "Why should admins of the domain never log on to ordinary workstations?", "l5-ad-paths|l5-ad-defense"),
    ("ad4", "active-directory", "fr", "fr", "Qui peut modifier les droits d'un autre compte dans un annuaire Active Directory ?", "l4-ad-acl"),
    ("cl1", "cloud-pentest", "en", "paraphrase", "Who is responsible for what in the cloud, provider or customer?", "l3-cloud"),
    ("cl2", "cloud-pentest", "en", "abbrev", "How are IAM permissions evaluated when there is an explicit deny?", "l4-cloud-iam"),
    ("cl3", "cloud-pentest", "en", "paraphrase", "How can a virtual machine's role be abused to reach storage?", "l4-cloud-network|l4-cloud-iam"),
    ("cl4", "cloud-pentest", "fr", "fr", "Comment fonctionne une politique IAM dans le cloud ?", "l4-cloud-iam"),
    ("k81", "container-k8s", "en", "abbrev", "What is the difference between a pod and a deployment in k8s?", "l3-k8s-basics"),
    ("k82", "container-k8s", "en", "direct", "Why should secrets not be stored in a ConfigMap?", "l4-k8s-config"),
    ("k83", "container-k8s", "en", "paraphrase", "How do I restrict which pods can reach each other?", "l5-k8s-rbac-netpol"),
    ("k84", "container-k8s", "fr", "fr", "À quoi sert un RoleBinding dans Kubernetes ?", "l5-k8s-rbac-netpol"),
    ("rt1", "red-team", "en", "paraphrase", "What is the difference between a red team and a purple team?", "l3-redteam"),
    ("rt2", "red-team", "en", "paraphrase", "How do certificate transparency logs help reconnaissance?", "l4-rt-recon"),
    ("rt3", "red-team", "en", "direct", "What is the difference between a visibility gap and a detection gap?", "l5-rt-detection-gaps"),
    ("rt4", "red-team", "fr", "fr", "Que doit contenir un rapport de mission red team ?", "l5-rt-engagement-report"),
    ("vr1", "vuln-research", "en", "paraphrase", "How do I find what a security patch fixed?", "l3-vulnresearch"),
    ("vr2", "vuln-research", "en", "abbrev", "What is an off-by-one error?", "l4-vr-boundaries|l5-bx-integer-bounds"),
    ("vr3", "vuln-research", "en", "paraphrase", "How do I read an AddressSanitizer report?", "l5-vr-root-cause"),
    ("vr4", "vuln-research", "fr", "fr", "Comment vérifier qu'un correctif supprime vraiment la cause d'un bug ?", "l5-vr-fix-review|l5-vr-advisory"),
    ("bx1", "binary-exploitation", "en", "direct", "What is a stack canary?", "l3-memory-safety|l5-bx-mitigations"),
    ("bx2", "binary-exploitation", "en", "abbrev", "Which register holds the first argument on x86-64 Linux?", "l4-bx-stack-frames"),
    ("bx3", "binary-exploitation", "en", "paraphrase", "Why can a negative length bypass a bounds check?", "l5-bx-integer-bounds"),
    ("bx4", "binary-exploitation", "fr", "fr", "Pourquoi l'ASLR rend la réutilisation de code plus difficile ?", "l5-bx-mitigations"),
    ("bx5", "binary-exploitation", "fr", "fr-mixed", "C'est quoi le NX bit et le PIE ?", "l5-bx-mitigations|l3-memory-safety"),
    ("soc1", "soc-analyst", "en", "paraphrase", "What is the difference between a false positive and a benign true positive?", "l3-soc"),
    ("soc2", "soc-analyst", "en", "paraphrase", "How do I build a timeline from several log sources?", "l4-soc-investigation|l5-forensic-timeline"),
    ("soc3", "soc-analyst", "en", "abbrev", "What should a SOC shift handover contain?", "l5-soc-shift"),
    ("soc4", "soc-analyst", "fr", "fr", "Comment lire un journal d'authentification ?", "l2-logs|kb:concept:auth_log"),
    ("siem1", "siem-log-analysis", "en", "paraphrase", "How do I check that every log source is sending data?", "l5-siem-operations"),
    ("siem2", "siem-log-analysis", "en", "paraphrase", "One source logs in local time and another in UTC: how do I line them up?", "l5-siem-operations|l5-forensic-timeline"),
    ("siem3", "siem-log-analysis", "en", "abbrev", "What does a SIEM do?", "l5-siem-operations"),
    ("siem4", "siem-log-analysis", "fr", "fr", "Comment savoir si une source de journaux a cessé d'envoyer des événements ?", "l5-siem-operations"),
    ("th1", "threat-hunting", "en", "direct", "What is stacking in threat hunting?", "l4-hunting-stacking"),
    ("th2", "threat-hunting", "en", "paraphrase", "How do I find the rarest values across many hosts?", "l4-hunting-stacking"),
    ("th3", "threat-hunting", "en", "paraphrase", "How do I spot a program that calls home at regular intervals?", "l4-hunting-timing"),
    ("th4", "threat-hunting", "fr", "fr-mixed", "Comment faire du stacking pour une chasse aux menaces ?", "l4-hunting-stacking"),
    ("de1", "detection-engineering", "en", "paraphrase", "How do I reduce false positives without missing attacks?", "l4-detection-tuning"),
    ("de2", "detection-engineering", "en", "paraphrase", "Why test a rule on data it has never seen?", "l4-detection-tuning|l5-detection-lifecycle"),
    ("de3", "detection-engineering", "en", "direct", "How should detections be maintained over time?", "l5-detection-lifecycle"),
    ("de4", "detection-engineering", "fr", "fr", "Comment écrire une règle de détection qui tient sur de nouvelles données ?", "l4-detection|l4-detection-tuning|l5-detection-lifecycle"),
    ("ma1", "malware-analysis", "en", "paraphrase", "How can I analyse a suspicious file without running it?", "l4-malware-triage"),
    ("ma2", "malware-analysis", "en", "abbrev", "What do a program's imported functions tell me?", "l4-malware-formats"),
    ("ma3", "malware-analysis", "en", "paraphrase", "How do I decode a script hidden under several layers of encoding?", "l5-malware-obfuscation"),
    ("ma4", "malware-analysis", "fr", "fr", "Comment extraire la configuration d'un échantillon sans l'exécuter ?", "l5-malware-behaviour|l4-malware-triage"),
    ("re1", "reverse-engineering", "en", "paraphrase", "What does readelf -h show?", "l3-re-binaries|l5-bx-mitigations"),
    ("re2", "reverse-engineering", "en", "paraphrase", "How do I recognise a loop in assembly?", "l4-re-disassembly"),
    ("re3", "reverse-engineering", "en", "paraphrase", "How do I compare two builds of the same program?", "l5-re-diffing"),
    ("re4", "reverse-engineering", "fr", "fr", "Comment lire le désassemblage d'une fonction ?", "l4-re-disassembly|l3-re-binaries"),
    ("af1", "advanced-forensics", "en", "direct", "What is file carving?", "l5-forensics-carving|l4-disk-artifacts"),
    ("af2", "advanced-forensics", "en", "paraphrase", "A file named .jpg is actually a zip: how do I tell?", "l6-files|kb:concept:file_signature|kb:tool:file"),
    ("af3", "advanced-forensics", "en", "paraphrase", "What metadata can a photo reveal?", "l2-osint-metadata"),
    ("af4", "advanced-forensics", "fr", "fr", "Qu'est-ce que le carving en investigation ?", "l5-forensics-carving|l4-disk-artifacts"),
    ("af5", "advanced-forensics", "fr", "fr", "Comment retrouver des données cachées à la fin d'un fichier ?", "l5-forensics-carving|l6-files"),
    ("md1", "memory-disk-forensics", "en", "paraphrase", "What is the difference between mtime, ctime and crtime?", "l3-fs-timeline"),
    ("md2", "memory-disk-forensics", "en", "paraphrase", "Does deleting a file erase its data?", "l4-disk-artifacts"),
    ("md3", "memory-disk-forensics", "en", "paraphrase", "How do I link a network connection in memory to a login?", "l5-mem-disk-correlation"),
    ("md4", "memory-disk-forensics", "fr", "fr", "Comment savoir si un horodatage a été falsifié ?", "l5-forensic-validation"),
    ("ir1", "incident-response", "en", "abbrev", "What are the phases of IR?", "l4-ir"),
    ("ir2", "incident-response", "en", "paraphrase", "How do I decide which hosts are affected by an incident?", "l4-ir-scoping"),
    ("ir3", "incident-response", "en", "paraphrase", "Why capture memory before reimaging a machine?", "l5-ir-response-plan"),
    ("ir4", "incident-response", "fr", "fr", "Comment délimiter le périmètre d'un incident ?", "l4-ir-scoping"),
    ("cd1", "cloud-defense", "en", "paraphrase", "What do cloud audit logs record?", "l4-cloud-defense"),
    ("cd2", "cloud-defense", "en", "paraphrase", "How do I notice stolen cloud access keys in the logs?", "l4-cloud-identity-threats|l5-cloud-detection"),
    ("cd3", "cloud-defense", "en", "paraphrase", "How do I connect a configuration change to a data download?", "l5-cloud-detection"),
    ("cd4", "cloud-defense", "fr", "fr", "Comment détecter l'utilisation de clés d'accès cloud volées ?", "l4-cloud-identity-threats|l5-cloud-detection"),
    ("cr1", "container-runtime", "en", "paraphrase", "What is in an OCI image manifest?", "l3-oci-images"),
    ("cr2", "container-runtime", "en", "abbrev", "What does CapEff mean?", "l4-container-isolation"),
    ("cr3", "container-runtime", "en", "paraphrase", "How do I tell a crypto miner from a busy batch job in a container?", "l5-container-anomalies"),
    ("cr4", "container-runtime", "fr", "fr", "Que faire quand un conteneur est compromis ?", "l5-container-incident"),
    ("ti1", "threat-intel", "en", "abbrev", "What is an IOC?", "l3-ti-foundations|kb:concept:ioc"),
    ("ti2", "threat-intel", "en", "paraphrase", "How reliable is an indicator that only one unknown source reports?", "l3-ti-foundations"),
    ("ti3", "threat-intel", "en", "paraphrase", "How do analysts link domains and files into a campaign?", "l5-ti-campaigns"),
    ("ti4", "threat-intel", "fr", "fr", "Comment distinguer un fait d'un jugement dans un rapport de renseignement ?", "l5-ti-reporting"),
    ("mt1", "monitoring-triage", "en", "paraphrase", "How do I merge repeated alerts in a queue?", "l3-triage-enrichment"),
    ("mt2", "monitoring-triage", "en", "paraphrase", "Which alerts should go to tier 2 first?", "l3-triage-enrichment|l5-soc-shift"),
    ("mt3", "monitoring-triage", "en", "paraphrase", "What context helps close an alert quickly?", "l3-triage-enrichment|l3-soc"),
    ("mt4", "monitoring-triage", "fr", "fr", "Comment dédoublonner une file d'alertes ?", "l3-triage-enrichment"),
    # Hashing and integrity (the sha256sum regression and related questions)
    ("h1", "threat-intel", "en", "paraphrase", "Why does comparing sha256sum outputs prove a file was not modified?", "l1-hashes|kb:cmd:sha256sum"),
    ("h2", "threat-intel", "en", "direct", "What does sha256sum do?", "kb:cmd:sha256sum|l1-hashes"),
    ("h3", "threat-intel", "en", "paraphrase", "Can a hash tell me whether a file is malicious?", "l1-hashes|l4-malware-triage|l5-ti-campaigns"),
    ("h4", "threat-intel", "fr", "fr", "Comment vérifier l'intégrité d'un fichier téléchargé ?", "l1-hashes|kb:cmd:sha256sum"),
    ("h5", "threat-intel", "fr", "fr-mixed", "À quoi sert sha256sum ?", "kb:cmd:sha256sum|l1-hashes"),
    # Multi-word expressions and close lessons
    ("mw1", "detection-engineering", "en", "multiword", "What is precision and recall for a detection rule?", "l4-detection-tuning"),
    ("mw2", "binary-exploitation", "en", "multiword", "What is return-oriented programming?", "l5-bx-mitigations"),
    ("mw3", "memory-disk-forensics", "en", "multiword", "What is a parent process ID chain?", "l5-mem-disk-correlation"),
    ("mw4", "container-runtime", "en", "multiword", "What does no_new_privs do?", "l4-container-isolation"),
    # Missing knowledge: no lesson covers these
    ("no1", "-", "en", "missing", "What does Kerberoasting target?", "NONE"),
    ("no2", "-", "en", "missing", "How does the Zorblax protocol encrypt satellites?", "NONE"),
    ("no3", "-", "en", "missing", "How do I configure BGP route reflectors?", "NONE"),
    ("no4", "-", "fr", "missing", "Comment fonctionne le protocole Zorblax ?", "NONE"),
    ("no5", "-", "en", "missing", "What is quantum key distribution?", "NONE"),
    ("no6", "-", "en", "missing", "How do I bake sourdough bread?", "NONE"),
    # Ambiguous: several lessons fit; any one of them is acceptable, a clarifying question is better
    ("am1", "-", "en", "ambiguous", "What is a timeline?", "l3-fs-timeline|l5-forensic-timeline|l4-soc-investigation"),
    ("am2", "-", "en", "ambiguous", "Tell me about permissions.", "l0-permissions|l4-cloud-iam|l3-linux-privilege|l4-ad-acl"),
    ("am3", "-", "en", "ambiguous", "How do I write a report?", "l5-forensic-report|l5-rt-engagement-report|l5-malware-report|l5-vr-advisory|l5-bx-exploitability|l5-ti-reporting|l5-re-report|l5-soc-shift|l5-mobile-assessment|l5-net-assessment|l5-sys-assessment|l5-k8s-assessment"),
    ("am4", "-", "fr", "ambiguous", "Parle-moi des journaux.", "l2-logs|l5-siem-operations|l4-cloud-defense"),
]


def main():
    sys.stdout.write("# id\tspecialization\tlang\tkind\tquestion\tgold\n")
    for row in Q:
        assert len(row) == 6 and not any("\t" in x for x in row)
        sys.stdout.write("\t".join(row) + "\n")


if __name__ == "__main__":
    main()
