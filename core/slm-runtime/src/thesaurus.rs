//! Curated cybersecurity thesaurus for the trainer's retrieval (Batch 10): each concept lists the
//! ways learners and lessons name it in English and French (words, abbreviations, multi-word
//! expressions). A source and a question that both mention a concept share its token `cx_<name>`,
//! so "rarest values across hosts" meets a lesson about stacking, and "carving en investigation"
//! meets "Données cachées … carving". Variants are matched as whole words or phrases, lower case,
//! accents and plurals tolerated. This is vocabulary, not answers: no challenge content is here.

use std::collections::HashSet;
use std::sync::OnceLock;

/// (concept, variants). A variant with a space is a phrase; otherwise a word (light-stemmed).
pub const CONCEPTS: &[(&str, &[&str])] = &[
    ("hash", &["hash", "hashes", "hashing", "sha256sum", "sha256", "sha-256", "sha1sum", "sha1", "md5", "md5sum", "checksum", "digest", "empreinte", "empreintes", "fingerprint", "hachage", "haché"]),
    ("availability", &["installed", "is it installed", "available", "disponible", "installé", "provided by", "fourni par", "busybox", "applet"]),
    ("download_check", &["download", "downloads", "downloaded", "télécharger", "téléchargé", "téléchargée", "téléchargement", "téléchargements"]),
    ("integrity", &["integrity", "intégrité", "integrite", "modified", "modifié", "tamper", "tampered", "tampering", "altered", "altéré", "unchanged", "not changed", "identical", "identique", "compare with the published", "published value", "valeur publiée"]),
    ("carving", &["carving", "carve", "carved", "file recovery", "recover deleted", "récupération de fichiers", "récupérer des fichiers", "données cachées", "hidden data", "appended data", "données ajoutées", "à la fin d'un fichier", "end of a file"]),
    ("forensics", &["forensic", "forensics", "forensique", "investigation numérique", "investigation", "enquête numérique", "digital investigation", "examiner"]),
    ("threat_hunting", &["threat hunting", "threat hunt", "hunting", "hunt", "hunts", "chasse aux menaces", "chasse", "traque"]),
    ("stacking", &["stacking", "empilement", "empiler", "stack counting", "least frequent", "least common", "rarest", "rare values", "valeurs rares", "les plus rares", "long tail", "frequency count"]),
    ("beaconing", &["beacon", "beacons", "beaconing", "regularity", "régularité", "on a schedule", "evenly spaced", "régulièrement espacés", "calls home", "call home", "phone home", "regular intervals", "regular interval", "intervalles réguliers", "périodique", "periodic", "fixed interval", "jitter"]),
    ("source_health", &["source health", "santé des sources", "sending data", "stopped sending", "cessé d'envoyer", "envoyer des événements", "collector", "collecteur", "ingestion", "events per hour", "événements par heure", "silent source", "source muette", "data gap", "trou dans les données", "log source", "source de journaux"]),
    ("time_normalisation", &["time zone", "timezone", "fuseau horaire", "fuseau", "utc", "local time", "heure locale", "clock offset", "décalage horaire", "normalise", "normalize", "normalisation", "line them up"]),
    ("siem", &["siem", "log platform", "plateforme de journaux", "log management", "gestion des journaux", "splunk", "elastic"]),
    ("false_positive", &["false positive", "false positives", "faux positif", "faux positifs", "benign true positive", "vrai positif bénin"]),
    ("deduplication", &["deduplicate", "deduplication", "dédoublonner", "dédoublonnage", "merge repeated", "repeated alerts", "alertes répétées", "duplicate alerts", "doublons", "same alert"]),
    ("escalation", &["escalate", "escalation", "escalader", "escalade", "tier 2", "tier two", "niveau 2", "second level"]),
    ("triage", &["triage", "trier", "tri des alertes", "alert queue", "file d'alertes", "queue of alerts"]),
    ("enrichment", &["enrich", "enrichment", "enrichir", "enrichissement", "context to close", "asset criticality", "criticité"]),
    ("authentication", &["authentication", "authn", "authentifier", "authentification", "login", "log in", "sign in", "sign-in", "connexion", "who the user is", "which user", "who is sending", "prove who", "identity of the user"]),
    ("authorization", &["authorization", "authorisation", "authz", "access control", "contrôle d'accès", "allowed to", "autorisé à", "privileges to"]),
    ("session", &["session", "sessions", "cookie", "cookies", "session token", "jeton de session", "stolen session"]),
    ("hidden_content", &["hidden pages", "hidden content", "contenu caché", "pages cachées", "not link", "does not link", "unlinked", "directory brute force", "content discovery", "énumération de répertoires", "ffuf", "dirb", "gobuster"]),
    ("sqli", &["sql injection", "injection sql", "sqli", "union select", "or 1=1"]),
    ("segmentation", &["segmentation", "segmenter", "network zones", "zones", "zone", "cloisonnement", "firewall rules", "règles de pare-feu", "talk to the database", "reach the database"]),
    ("file_permissions", &["file permissions", "permissions", "droits", "rwx", "ls -l", "chmod", "who is allowed to read", "allowed to read", "lire un fichier", "mode bits"]),
    ("setuid", &["setuid", "suid", "set-uid", "setgid", "sgid"]),
    ("hardening", &["hardening", "harden", "durcir", "durcissement", "baseline", "baselines", "cis", "benchmark", "checklist", "référentiel", "liste de contrôle"]),
    ("kubernetes", &["kubernetes", "k8s", "pod", "pods", "deployment", "kubectl", "cluster"]),
    ("k8s_rbac", &["rbac", "rolebinding", "role binding", "clusterrole", "clusterrolebinding", "networkpolicy", "network policy", "network policies", "politique réseau"]),
    ("k8s_secrets", &["configmap", "configmaps", "secret", "secrets", "kubernetes secret"]),
    ("containers", &["container", "containers", "conteneur", "conteneurs", "docker", "oci", "image layers", "couches"]),
    ("capabilities", &["capability", "capabilities", "capacité", "capacités", "capeff", "cap_sys_admin", "cap_sys_ptrace", "no_new_privs", "nonewprivs", "seccomp"]),
    ("namespaces", &["namespace", "namespaces", "pid namespace", "espace de noms"]),
    ("cryptomining", &["miner", "mining", "cryptominer", "crypto miner", "minage", "mineur", "cpu throttling", "throttled", "étranglement"]),
    ("container_incident", &["compromised container", "conteneur compromis", "container is compromised", "conteneur est compromis", "runtime incident", "incident d'exécution", "runtime policy", "allowlist policy"]),
    ("oci_manifest", &["manifest", "manifeste", "index.json", "image config", "oci image", "image oci"]),
    ("iam", &["iam", "identity policy", "identity policies", "politique iam", "policy", "policies", "explicit deny", "refus explicite", "wildcard principal", "principal"]),
    ("instance_role", &["instance role", "vm role", "machine's role", "rôle d'instance", "metadata service", "imds", "service de métadonnées", "virtual machine's role"]),
    ("cloud_audit", &["audit log", "audit logs", "cloudtrail", "journaux d'audit", "control plane", "plan de contrôle", "data plane", "plan de données", "configuration change"]),
    ("stolen_keys", &["stolen keys", "clé volée", "clés volées", "clé cloud est volée", "identifiants cloud volés", "clés d'accès cloud volées", "stolen access keys", "access keys", "clés d'accès", "clés volées", "leaked keys", "stolen credentials", "identifiants volés"]),
    ("shared_responsibility", &["shared responsibility", "responsabilité partagée", "provider or customer", "fournisseur ou client"]),
    ("active_directory", &["active directory", "domain controller", "contrôleur de domaine", "annuaire", "ldap", "gpo"]),
    ("kerberos", &["kerberos", "ticket", "tickets", "tgt", "tgs", "4768", "4769"]),
    ("ad_acl", &["acl", "acls", "ace", "genericall", "writedacl", "delegation", "délégation", "change the rights", "modifier les droits"]),
    ("tiering", &["tiering", "tier 0", "tier0", "admin tier", "niveaux d'administration", "log on to ordinary workstations", "privileged access workstation"]),
    ("red_team", &["rt", "red team", "blue team", "purple team", "équipe rouge", "équipe bleue", "purple teaming"]),
    ("recon", &["reconnaissance", "recon", "certificate transparency", "transparence des certificats", "passive enumeration", "attack surface", "surface d'attaque"]),
    ("rules_of_engagement", &["rules of engagement", "règles d'engagement", "roe", "scope", "périmètre autorisé"]),
    ("engagement_report", &["engagement report", "rapport de mission", "pentest report", "rapport de test d'intrusion", "red team report"]),
    ("detection_gap", &["detection gap", "trou de détection", "visibility gap", "trou de visibilité", "nothing fired", "no alert", "aucune alerte"]),
    ("patch_diff", &["patch", "patches", "patched", "fix", "fixed", "correctif", "correctifs", "corrigé", "diff"]),
    ("sanitizer", &["asan", "addresssanitizer", "address sanitizer", "sanitizer", "sanitizers", "heap-buffer-overflow", "stack-buffer-overflow"]),
    ("off_by_one", &["off-by-one", "off by one", "erreur d'un octet", "fencepost"]),
    ("integer_bugs", &["integer overflow", "integer truncation", "signedness", "signed length", "negative length", "longueur négative", "dépassement d'entier", "troncature"]),
    ("stack_canary", &["stack canary", "canary", "canari", "canari de pile", "stack protector", "__stack_chk_fail"]),
    ("aslr_pie", &["aslr", "pie", "position-independent", "address space layout", "randomisation", "randomization"]),
    ("nx", &["nx", "nx bit", "dep", "non-executable", "non exécutable", "execstack", "gnu_stack"]),
    ("rop", &["rop", "return-oriented programming", "return oriented", "code reuse", "réutilisation de code", "gadget", "gadgets"]),
    ("calling_convention", &["calling convention", "convention d'appel", "first argument", "premier argument", "rdi", "rsi", "registers", "registres", "register", "registre"]),
    ("stack_frame", &["stack frame", "cadre de pile", "prologue", "saved return address", "adresse de retour", "rbp"]),
    ("disassembly", &["disassembly", "désassemblage", "assembly", "assembleur", "objdump", "listing", "loop in assembly", "boucle"]),
    ("elf", &["elf", "readelf", "elf header", "en-tête elf", "binary format", "format binaire"]),
    ("binary_diff", &["binary diffing", "compare two builds", "two builds", "deux builds", "bindiff", "version 1 and version 2"]),
    ("soc", &["soc", "security operations center", "centre des opérations de sécurité", "analyst", "analyste"]),
    ("shift_handover", &["handover", "shift", "passation", "poste", "relève"]),
    ("timeline", &["timeline", "chronologie", "frise"]),
    ("timestamps", &["mtime", "ctime", "crtime", "atime", "birth time", "heure de naissance", "timestamps", "horodatage", "horodatages"]),
    ("timestomping", &["timestomp", "timestomping", "falsified timestamp", "forged timestamp", "horodatage falsifié", "falsifié", "faked time", "utime"]),
    ("deletion", &["deleted", "deleting", "delete", "supprimé", "supprimer", "suppression", "erase", "effacé", "inode", "inodes"]),
    ("memory_disk", &["memory forensics", "mémoire", "memory capture", "capture mémoire", "pslist", "netscan", "ppid", "parent process", "processus parent", "parent chain", "process tree"]),
    ("file_signature", &["file signature", "magic bytes", "signature de fichier", "real type", "vrai type", "extension", "actually a zip", "file type"]),
    ("metadata", &["metadata", "métadonnées", "exif", "exiftool", "gps"]),
    ("incident_response", &["ir", "incident response", "réponse à incident", "phases of ir", "ir lifecycle", "containment", "confinement", "eradication", "éradication", "recovery", "reprise"]),
    ("scoping", &["scope", "scoping", "périmètre", "délimiter", "affected hosts", "machines touchées", "which hosts are affected"]),
    ("memory_capture", &["capture memory", "memory before", "capturer la mémoire", "reimage", "réinstaller", "power off", "éteindre"]),
    ("malware", &["malware", "malicious", "malveillant", "malveillants", "logiciel malveillant", "maliciel", "sample", "échantillon"]),
    ("malware_static", &["without running", "sans l'exécuter", "sans exécuter", "static analysis", "analyse statique", "suspicious file", "fichier suspect", "triage"]),
    ("imports", &["imports", "imported functions", "fonctions importées", "dynamic symbols", "dynsym"]),
    ("obfuscation", &["obfuscation", "obfuscated", "obscurci", "layers of encoding", "couches d'encodage", "base64 then gzip", "packed", "packer"]),
    ("malware_config", &["configuration extraction", "extract the configuration", "extraire la configuration", "embedded configuration", "configuration embarquée", "sandbox report", "rapport de bac à sable"]),
    ("ioc", &["ioc", "iocs", "indicator of compromise", "indicators of compromise", "indicateur de compromission", "indicateurs de compromission", "indicator", "indicators", "indicateur"]),
    ("source_reliability", &["reliability", "reliable", "fiabilité", "fiable", "confidence", "confiance", "admiralty", "unknown source", "source inconnue", "corroboration", "corroborate"]),
    ("campaign", &["campaign", "campagne", "pivot", "pivots", "attribution", "diamond model", "modèle du diamant"]),
    ("intel_reporting", &["fact", "facts", "fait", "faits", "judgement", "judgment", "jugement", "hypothesis", "hypothèse", "intelligence report", "rapport de renseignement", "tlp"]),
    ("detection_rule", &["detection rule", "règle de détection", "rule", "rules", "règle", "règles", "sigma"]),
    ("held_out", &["held-out", "held out", "never seen", "jamais vues", "unseen data", "test set", "dev set", "new data", "nouvelles données", "over-fitting", "overfitting", "sur-apprentissage", "surapprentissage", "tenu à part", "jeu tenu à part", "tient sur", "holds up"]),
    ("precision_recall", &["precision", "recall", "précision", "rappel", "false negatives", "missing attacks", "manquer des attaques"]),
    ("detection_lifecycle", &["maintained", "maintenance", "lifecycle", "cycle de vie", "coverage", "couverture", "over time"]),
    ("dns", &["dns", "name resolution", "résolution de noms", "resolver", "résolveur", "domain name"]),
    ("ports", &["port", "ports", "ip address", "adresse ip", "tcp", "udp"]),
    ("auth_log", &["auth.log", "authentication log", "journal d'authentification", "sshd", "failed password", "accepted password"]),
    ("apk", &["apk", "android", "manifest android", "androidmanifest", "exported", "activity", "activité exportée"]),
    ("mobile_api", &["mobile api", "api mobile", "certificate pinning", "épinglage", "token storage"]),
];

fn norm(s: &str) -> String {
    let t: String = s.to_lowercase().chars().map(|c| if c.is_alphanumeric() || "'._-|=".contains(c) { c } else { ' ' }).collect();
    format!(" {} ", t.split_whitespace().collect::<Vec<_>>().join(" "))
}

fn deaccent(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            'à' | 'â' | 'ä' => 'a',
            'é' | 'è' | 'ê' | 'ë' => 'e',
            'î' | 'ï' => 'i',
            'ô' | 'ö' => 'o',
            'û' | 'ù' | 'ü' => 'u',
            'ç' => 'c',
            c => c,
        })
        .collect()
}

/// The concept tokens (`cx_<name>`) a text mentions, in thesaurus order, without duplicates.
pub fn concepts(text: &str) -> Vec<String> {
    concepts_and_phrase_words(text).0
}

/// The concepts a text mentions, and the words that belong to the multi-word expressions it
/// matched (in a question, the concept token stands for them, so they are not counted twice).
pub fn concepts_and_phrase_words(text: &str) -> (Vec<String>, Vec<String>) {
    // French elisions: l'intégrité → l' intégrité.
    let t = deaccent(&norm(&text.replace(['\'', '’'], "' ")));
    let mut words: HashSet<String> = HashSet::new();
    for w in t.split_whitespace().map(|w| w.trim_matches(|c| c == '.' || c == '-' || c == '\'')) {
        words.insert(plural(w));
        words.insert(w.to_string());
    }
    let mut phrase_words: Vec<String> = vec![];
    let mut out = vec![];
    for (name, variants) in table() {
        let mut hit = false;
        for (v, phrase) in variants {
            if *phrase {
                if t.contains(&format!(" {v} ")) || t.contains(&format!(" {v}")) {
                    hit = true;
                    phrase_words.extend(v.split_whitespace().map(|w| w.trim_matches('\'').to_string()).filter(|w| !w.is_empty()));
                }
            } else if words.contains(v) {
                hit = true;
            }
        }
        if hit {
            out.push(name.clone());
        }
    }
    (out, phrase_words)
}

/// Plurals only: "stack" must not become "stacking".
fn plural(w: &str) -> String {
    for suf in ["es", "s"] {
        if w.chars().count() > suf.len() + 3 && w.ends_with(suf) && !w.ends_with("ss") {
            return w[..w.len() - suf.len()].to_string();
        }
    }
    w.to_string()
}

/// The thesaurus normalised once: (cx_name, [(variant, is_phrase)]); a word variant is stored
/// without its plural, and matched against a text's words and their singulars.
fn table() -> &'static Vec<(String, Vec<(String, bool)>)> {
    static T: OnceLock<Vec<(String, Vec<(String, bool)>)>> = OnceLock::new();
    T.get_or_init(|| {
        CONCEPTS
            .iter()
            .map(|(name, variants)| {
                let vs = variants
                    .iter()
                    .map(|v| {
                        let v = deaccent(&v.to_lowercase().replace(['\'', '’'], "' ")).split_whitespace().collect::<Vec<_>>().join(" ");
                        let phrase = v.contains(' ') || v.contains('|');
                        (if phrase { v } else { plural(&v) }, phrase)
                    })
                    .collect();
                (format!("cx_{name}"), vs)
            })
            .collect()
    })
}

/// The wording of each concept two texts share, as it appears in them ("hash", or "hash / empreinte"
/// when they use different variants), at most `max`.
pub fn shared_terms(a: &str, b: &str, max: usize) -> Vec<String> {
    let (ta, tb) = (deaccent(&norm(&a.replace(['\'', '’'], "' "))), deaccent(&norm(&b.replace(['\'', '’'], "' "))));
    let found = |t: &str, v: &str, phrase: bool| if phrase { t.contains(&format!(" {v} ")) } else { t.split_whitespace().any(|w| plural(w.trim_matches(|c| c == '.' || c == '\'')) == v) };
    let mut out = vec![];
    for (_, variants) in table() {
        let va = variants.iter().find(|(v, p)| found(&ta, v, *p));
        let vb = variants.iter().find(|(v, p)| found(&tb, v, *p));
        if let (Some(x), Some(y)) = (va, vb) {
            out.push(if x.0 == y.0 { x.0.clone() } else { format!("{} / {}", x.0, y.0) });
            if out.len() >= max {
                break;
            }
        }
    }
    out
}

/// Whether a single word is one of the thesaurus's variants.
pub fn is_variant(word: &str) -> bool {
    !word.contains(' ') && !concepts(word).is_empty()
}

#[cfg(test)]
mod tests {
    use super::concepts;

    #[test]
    fn variants_in_both_languages_meet() {
        assert!(concepts("Qu'est-ce que le carving en investigation ?").contains(&"cx_carving".to_string()));
        assert!(concepts("Données cachées et ajoutées : signatures et carving").contains(&"cx_carving".to_string()));
        assert!(concepts("How do I find the rarest values across many hosts?").contains(&"cx_stacking".to_string()));
        assert!(concepts("Why does comparing sha256sum outputs prove a file was not modified?").contains(&"cx_integrity".to_string()));
        assert!(concepts("Comment savoir si une source de journaux a cessé d'envoyer des événements ?").contains(&"cx_source_health".to_string()));
        assert!(concepts("What are the phases of IR?").contains(&"cx_incident_response".to_string()));
        assert!(!concepts("What is a stack canary?").contains(&"cx_stacking".to_string()), "stack is not stacking");
    }
}
