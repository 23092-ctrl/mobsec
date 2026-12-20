#!/usr/bin/env python3
"""Specialization completion batch 4, part 2: system security assessment and container/Kubernetes
security. Static, exported configuration of fictional systems and clusters:

  system:     configuration exports (passwd, sudoers, cron, file listings, sshd_config, services);
              the professional stage's fix is made in local copies and checked against a baseline.
  kubernetes: Dockerfiles, YAML manifests and JSON exports in the style of `kubectl get -o json`.
              There is no cluster: kubectl and docker are not available in the app, so this is a
              configuration review, never a live-cluster assessment.

    python3 labs/spec_labs5.py && python3 labs/cases.py
"""
import json
import os

import evolution_labs as ev
import mixed_labs as mx
from spec_labs4 import FORM_CHECK, build, code_for, template

IDS = ("sy-01", "sy-02", "k8-01", "k8-02", "k8-03", "k8-04", "k8-05")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


# ------------------------------------------------------------------------- systems ----

def web_to_root():
    ev.write("sy-01", "export/etc/passwd", "root:x:0:0:root:/root:/bin/bash\nwww-data:x:33:33:www-data:/var/www:/usr/sbin/nologin\n"
                                           "backup:x:34:34:backup:/var/backups:/usr/sbin/nologin\nops:x:1001:1001:ops:/home/ops:/bin/bash\n")
    ev.write("sy-01", "export/etc/group", "deploy:x:1500:www-data,ops\nbackup:x:34:\nadm:x:4:ops\n")
    ev.write("sy-01", "export/etc/sudoers", "root ALL=(ALL) ALL\n%adm ALL=(root) /usr/bin/journalctl\nbackup ALL=(root) NOPASSWD: /usr/local/bin/backup.sh\n")
    ev.write("sy-01", "export/etc/cron.d/nightly-report", "# m h dom mon dow user command\n15 2 * * * root /opt/report/run.sh\n")
    ev.write("sy-01", "export/etc/cron.d/logrotate", "0 3 * * * root /usr/sbin/logrotate /etc/logrotate.conf\n")
    ev.write("sy-01", "export/file_list.txt", "-rwxr-xr-x root root   /usr/local/bin/backup.sh\n-rwxrwxr-x root deploy /opt/report/run.sh\n"
                                              "-rw-r--r-- root root   /etc/logrotate.conf\ndrwxr-x--- www-data www-data /var/www/uploads\n-rw-r----- root adm    /var/log/auth.log\n")
    ev.write("sy-01", "README.txt", "A configuration export of a fictional web server. Assume the web application (running as www-data) is compromised.\n"
                                    "Which single file's permissions let that account reach root? Flag: MOBSEC{<full path>}.\n")
    ev.lab(id="sy-01", title=T("From the web account to root", "Du compte web à root"), mode="unguided", level=6, skills=["privesc", "linux"], tools=[], minutes=20,
           domain="system", env="files", concepts=["privilege_boundary", "group_permissions", "cron", "sudo_review"],
           objective=T("Connect group membership, file permissions and scheduled jobs to find how a service account reaches root.",
                       "Relie groupes, permissions de fichiers et tâches planifiées pour trouver comment un compte de service atteint root."),
           steps={}, hints=T(["List everything that runs as root, then ask who can change each of those things.", "A group can grant write access as surely as ownership.",
                              "www-data belongs to a group that can write a program root runs every night."],
                             ["Liste tout ce qui tourne en root, puis demande qui peut modifier chacun.", "Un groupe peut donner l'écriture aussi sûrement que la propriété.",
                              "www-data appartient à un groupe qui peut modifier un programme lancé par root chaque nuit."]),
           solution=T("Root runs /opt/report/run.sh every night (cron.d/nightly-report). The file is rwxrwxr-x root:deploy, and www-data is in deploy: the web account can edit a script root executes, so a compromise of the web app becomes root by the next night. The sudo rule for backup is NOPASSWD but backup.sh is root-owned and not writable, and www-data is not backup; logrotate's files are root-only. Fix: chmod 755 /opt/report/run.sh (or chown root:root), remove www-data from deploy, and review every root job's script permissions.",
                      "root lance /opt/report/run.sh chaque nuit. Le fichier est rwxrwxr-x root:deploy, et www-data est dans deploy : le compte web peut modifier un script exécuté par root, donc une compromission de l'appli web devient root la nuit suivante. La règle sudo de backup est NOPASSWD mais backup.sh n'est pas modifiable, et www-data n'est pas backup. Correction : chmod 755 sur le script (ou chown root:root), retirer www-data de deploy, revoir les droits des scripts de toutes les tâches root."),
           flag="MOBSEC{/opt/report/run.sh}")


BASELINE_CHECK = r'''#!/usr/bin/env python3
"""Checks the local copies in config/ against baseline.md's controls and prints a code when every
control passes. It reads files only; nothing on the system is changed."""
import hashlib, json, os, re
LAB = "sy-02"
def read(p):
    return open(os.path.join("config", p), encoding="utf-8").read()
def sshd(key):
    m = re.findall(rf"^\s*{key}\s+(\S+)", read("sshd_config"), flags=re.M | re.I)
    return m[-1].lower() if m else ""
perms = {l.split()[1]: l.split()[0] for l in read("permissions.txt").splitlines() if l.strip()}
listen = read("listening.txt")
checks = [
    ("C1 root cannot log in over SSH", sshd("PermitRootLogin") == "no"),
    ("C2 SSH accepts keys only", sshd("PasswordAuthentication") == "no"),
    ("C3 no account may run everything without a password", not re.search(r"NOPASSWD:\s*ALL", read("sudoers"))),
    ("C4 /etc/shadow is not world-readable", perms.get("/etc/shadow", "")[-1:] == "0"),
    ("C5 the cache listens on localhost only", "0.0.0.0:6379" not in listen and "127.0.0.1:6379" in listen),
    ("C6 SSH still allows the ops admin group", "ops" in sshd("AllowGroups")),
]
for name, ok in checks:
    print(f"{'ok ' if ok else 'FAIL'}  {name}")
results = [ok for _, ok in checks]
print("verification code:", hashlib.sha256(f"{LAB}:{json.dumps(results)}".encode()).hexdigest()[:12]) if all(results) else print("not yet")
'''


def system_assessment():
    ev.write("sy-02", "config/sshd_config", "Port 22\nPermitRootLogin yes\nPasswordAuthentication yes\nAllowGroups ops\n")
    ev.write("sy-02", "config/sudoers", "root ALL=(ALL) ALL\nops ALL=(ALL) NOPASSWD: ALL\n%adm ALL=(root) /usr/bin/journalctl\n")
    ev.write("sy-02", "config/permissions.txt", "644 /etc/passwd\n644 /etc/shadow\n440 /etc/sudoers\n")
    ev.write("sy-02", "config/listening.txt", "tcp 0.0.0.0:22 sshd\ntcp 0.0.0.0:443 nginx\ntcp 0.0.0.0:6379 redis\n")
    ev.write("sy-02", "evidence/auth.log", "".join(f"Dec 15 04:{m:02d}:{(m * 13) % 60:02d} srv sshd[{500 + m}]: Failed password for root from 203.0.113.77 port {42000 + m} ssh2\n" for m in range(30))
             + "Dec 15 04:31:02 srv sshd[540]: Accepted password for root from 203.0.113.77 port 42031 ssh2\n")
    ev.write("sy-02", "evidence/redis_info.txt", "redis 7 (synthetic export): protected-mode no, requirepass not set, bind 0.0.0.0\n")
    ev.write("sy-02", "baseline.md", "# Server baseline (fictional organisation)\nC1 Root cannot log in over SSH.\nC2 SSH accepts keys only.\n"
                                     "C3 No account may run every command without a password.\nC4 /etc/shadow is readable by root (and the shadow group) only.\n"
                                     "C5 Internal services (cache, databases) listen on localhost or the private interface only.\nC6 SSH stays reachable for the ops admin group.\n")
    ev.write("sy-02", "baseline_check.py", BASELINE_CHECK)
    ev.write("sy-02", "hardening_plan.md", template("Hardening plan", [("Findings", "each control that fails, with the evidence"), ("Incident note", "what auth.log shows, and what to do about it"),
                                                                       ("Changes", "the exact configuration changes, in order"), ("Verification", "baseline_check.py output and what it does not cover"),
                                                                       ("Residual risk", "what remains")]))
    ev.write("sy-02", "form_check.py", FORM_CHECK)
    flag = "MOBSEC{sys_" + code_for("sy-02", [True] * 6) + "}"
    ev.write("sy-02", "README.txt", "A fictional server's configuration (local copies in config/; the real system is not touched) and some evidence.\n"
                                    "Deliverables: checkpoints in the app; hardening_plan.md (python3 form_check.py hardening_plan.md Findings 'Incident note'\n"
                                    "Changes Verification 'Residual risk'); edit config/ until python3 baseline_check.py passes: flag MOBSEC{sys_<code>}.\n")
    ev.lab(id="sy-02", title=T("Server baseline review", "Revue de référentiel serveur"), mode="unguided", level=7, skills=["privesc", "linux", "logs"], tools=["python3"], minutes=45,
           domain="system", env="files", mixed=True, simulation=True, concepts=["security_baseline", "ssh_hardening", "sudo", "service_exposure", "verification"],
           objective=T("Assess a server against a baseline using configuration and logs, plan the hardening, apply it to local copies and verify it.",
                       "Évalue un serveur face à un référentiel avec sa configuration et ses journaux, planifie le durcissement, applique-le aux copies et vérifie-le."),
           steps={}, hints=T(["Go control by control: what does the configuration say, and what does the evidence show happened?",
                              "One finding was already used: the log shows how.", "Fix each control without breaking C6; the checker says which still fail."],
                             ["Avance contrôle par contrôle : que dit la configuration, que montrent les preuves ?", "Un constat a déjà été utilisé : le journal montre comment.",
                              "Corrige chaque contrôle sans casser C6 ; le vérificateur dit lesquels échouent encore."]),
           solution=T("C1 and C2 fail (root may log in with a password) and auth.log shows 30 failures from 203.0.113.77 then 'Accepted password for root': the weakness was used, so this is also an incident (rotate root's password, investigate the host). C3 fails (ops has NOPASSWD: ALL), C4 fails (/etc/shadow 644), C5 fails (redis on 0.0.0.0 without a password). Changes: PermitRootLogin no, PasswordAuthentication no (keeping AllowGroups ops), a limited sudo rule for ops, chmod 640 /etc/shadow, bind redis to 127.0.0.1 and set a password. baseline_check.py then passes and prints the code. It checks configuration text only, not a running system.",
                      "C1 et C2 échouent (root peut se connecter par mot de passe) et auth.log montre 30 échecs depuis 203.0.113.77 puis « Accepted password for root » : la faiblesse a été utilisée, c'est donc aussi un incident. C3 échoue (ops a NOPASSWD: ALL), C4 (/etc/shadow en 644), C5 (redis sur 0.0.0.0 sans mot de passe). Changements : PermitRootLogin no, PasswordAuthentication no (en gardant AllowGroups ops), une règle sudo limitée pour ops, chmod 640 /etc/shadow, redis sur 127.0.0.1 avec mot de passe. Le vérificateur passe alors ; il ne lit que la configuration, pas un système en marche."),
           flag=flag,
           stages=[mx.stage("used", "Which address got in over SSH?", "Quelle adresse est entrée par SSH ?", ["203.0.113.77"]),
                   mx.stage("sudo", "Which account can run every command as root without a password?", "Quel compte peut tout lancer en root sans mot de passe ?", ["ops"]),
                   mx.stage("exposed", "Which service listens on every interface without a password? (name)", "Quel service écoute sur toutes les interfaces sans mot de passe ? (nom)", ["redis"])])


# ------------------------------------------------------------------- kubernetes ----

def first_manifest():
    ev.write("k8-01", "app/Dockerfile", "FROM node:latest\nWORKDIR /app\nCOPY . .\nRUN npm install\nENV NODE_ENV=production\nEXPOSE 3000\nCMD [\"node\", \"server.js\"]\n")
    ev.write("k8-01", "app/deployment.yaml", """apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-web
spec:
  replicas: 2
  selector:
    matchLabels: {app: shop-web}
  template:
    metadata:
      labels: {app: shop-web}
    spec:
      containers:
        - name: web
          image: registry.example.invalid/shop-web:1.4.2
          securityContext:
            runAsNonRoot: true
            allowPrivilegeEscalation: false
          ports: [{containerPort: 3000}]
        - name: log-forwarder
          image: registry.example.invalid/log-forwarder:latest
          securityContext:
            privileged: true
""")
    ev.write("k8-01", "glossary.txt", "Pod: one or more containers scheduled together. Deployment: keeps N copies of a pod running.\n"
                                      "Service: a stable name and address for pods. securityContext: how the container runs (user, privileges).\n"
                                      "privileged: true = the container gets nearly all the host's powers.\n")
    ev.write("k8-01", "README.txt", "A fictional image definition and Kubernetes Deployment (static files; no cluster runs here). Read both.\n"
                                    "Which container in the Deployment runs with the host's powers? Flag: MOBSEC{<container name>}.\n")
    ev.lab(id="k8-01", title=T("Read a Dockerfile and a Deployment", "Lire un Dockerfile et un Deployment"), mode="guided", level=3, skills=["containers"], tools=[], minutes=10,
           domain="kubernetes", env="files", concepts=["image", "deployment", "pod", "security_context"],
           objective=T("Read an image definition and a Kubernetes Deployment and spot their basic security settings.",
                       "Lis une définition d'image et un Deployment Kubernetes et repère leurs réglages de sécurité de base."),
           steps=T(["cd /root/labs/k8-01/files && cat glossary.txt", "cat app/Dockerfile: which base image tag? which user runs the app?",
                    "cat app/deployment.yaml: list the containers and their securityContext", "Which container is privileged?"],
                   ["cd /root/labs/k8-01/files && cat glossary.txt", "cat app/Dockerfile : quelle étiquette d'image ? quel utilisateur lance l'app ?",
                    "cat app/deployment.yaml : liste les conteneurs et leur securityContext", "Quel conteneur est privilégié ?"]),
           hints=T(["A Deployment describes pods; each pod lists its containers.", "Look for securityContext under each container.", "privileged: true is the setting to look for."],
                   ["Un Deployment décrit des pods ; chaque pod liste ses conteneurs.", "Cherche securityContext sous chaque conteneur.", "privileged: true est le réglage à chercher."]),
           solution=T("The Dockerfile uses node:latest (an unpinned tag: builds change silently) and sets no USER, so the app would run as root inside the image. The Deployment fixes the user for the web container (runAsNonRoot, no privilege escalation) but its sidecar log-forwarder runs privileged with an unpinned :latest image: a compromise of that sidecar, or a malicious new image, reaches the node. Fixes: pin image tags (or digests), add USER in the Dockerfile, remove privileged and give the forwarder only what it needs.",
                      "Le Dockerfile utilise node:latest (étiquette non figée : les builds changent en silence) et ne fixe pas de USER : l'app tournerait en root dans l'image. Le Deployment corrige l'utilisateur du conteneur web, mais son sidecar log-forwarder tourne en privilégié avec une image :latest : sa compromission, ou une nouvelle image malveillante, atteint le nœud. Corrections : figer les étiquettes (ou empreintes), ajouter USER, retirer privileged."),
           flag="MOBSEC{log-forwarder}")


def config_secrets():
    ev.write("k8-02", "manifests/configmap.yaml", "apiVersion: v1\nkind: ConfigMap\nmetadata: {name: billing-config}\ndata:\n  LOG_LEVEL: info\n"
                                                  "  DB_HOST: db.billing.svc\n  DB_PASSWORD: Winter-2026-billing\n  FEATURE_EXPORT: \"true\"\n")
    ev.write("k8-02", "manifests/secret.yaml", "apiVersion: v1\nkind: Secret\nmetadata: {name: billing-api}\ntype: Opaque\ndata:\n  API_TOKEN: c2stYmlsbGluZy1leGFtcGxl\n")
    ev.write("k8-02", "manifests/deployment.yaml", "apiVersion: apps/v1\nkind: Deployment\nmetadata: {name: billing}\nspec:\n  template:\n    spec:\n      containers:\n"
                                                   "        - name: billing\n          image: registry.example.invalid/billing:2.1.0\n"
                                                   "          envFrom: [{configMapRef: {name: billing-config}}, {secretRef: {name: billing-api}}]\n"
                                                   "          resources: {}\n")
    ev.write("k8-02", "notes.txt", "ConfigMaps hold plain settings and are readable by anyone allowed to read configuration in the namespace.\n"
                                   "Secrets are base64-encoded (not encrypted by default) but can be restricted separately and encrypted at rest.\n")
    ev.write("k8-02", "README.txt", "Fictional manifests for a billing service (static files). Which setting is a secret stored in the wrong kind of\n"
                                    "object? Flag: MOBSEC{<key name>}.\n")
    ev.lab(id="k8-02", title=T("Configuration or secret?", "Configuration ou secret ?"), mode="guided", level=4, skills=["containers"], tools=[], minutes=10,
           domain="kubernetes", env="files", concepts=["configmap", "secret", "resource_limits", "base64"],
           objective=T("Separate configuration from secrets in Kubernetes manifests, and notice other common manifest weaknesses.",
                       "Sépare configuration et secrets dans des manifestes Kubernetes, et repère d'autres faiblesses courantes."),
           steps=T(["cat notes.txt", "cat manifests/configmap.yaml: which value is sensitive?", "cat manifests/secret.yaml: what does base64 -d show for API_TOKEN?",
                    "cat manifests/deployment.yaml: what is missing in resources?"],
                   ["cat notes.txt", "cat manifests/configmap.yaml : quelle valeur est sensible ?", "cat manifests/secret.yaml : que montre base64 -d pour API_TOKEN ?",
                    "cat manifests/deployment.yaml : que manque-t-il dans resources ?"]),
           hints=T(["Ask of each value: would I be comfortable if every developer could read it?", "A password belongs in a Secret, not a ConfigMap.",
                    "Secrets are only base64: access control and encryption at rest still matter."],
                   ["Demande pour chaque valeur : serais-je à l'aise si tous les développeurs la lisaient ?", "Un mot de passe va dans un Secret, pas une ConfigMap.",
                    "Les Secrets ne sont que du base64 : contrôle d'accès et chiffrement au repos restent nécessaires."]),
           solution=T("billing-config is a ConfigMap but holds DB_PASSWORD in clear: anyone with read access to configuration in the namespace can read it, and it ends up in deployment tooling and logs. It belongs in a Secret (with RBAC restricting who can read Secrets, and encryption at rest enabled). The Secret billing-api is only base64 (base64 -d shows the token): encoding, not protection. resources: {} sets no limits, so one pod can starve the node. Fixes: move the password, restrict Secret access, set requests and limits.",
                      "billing-config est une ConfigMap mais contient DB_PASSWORD en clair : quiconque peut lire la configuration du namespace le lit, et il finit dans les outils de déploiement et les journaux. Il doit aller dans un Secret (avec un RBAC qui limite la lecture des Secrets et le chiffrement au repos). Le Secret billing-api n'est que du base64 : un encodage, pas une protection. resources: {} ne fixe aucune limite. Corrections : déplacer le mot de passe, restreindre les Secrets, fixer requests et limits."),
           flag="MOBSEC{DB_PASSWORD}")


def rbac_review():
    rbac = {"clusterroles": [{"name": "view-pods", "rules": [{"resources": ["pods"], "verbs": ["get", "list"]}]},
                             {"name": "metrics-all", "rules": [{"resources": ["*"], "verbs": ["get", "list", "watch"]}]},
                             {"name": "deployer", "rules": [{"resources": ["deployments"], "verbs": ["get", "update", "patch"]}]}],
            "roles": [{"namespace": "billing", "name": "read-billing-secrets", "rules": [{"resources": ["secrets"], "verbs": ["get"], "resourceNames": ["billing-api"]}]}],
            "clusterrolebindings": [{"name": "metrics", "role": "metrics-all", "subjects": [{"kind": "ServiceAccount", "namespace": "monitoring", "name": "metrics-reader"}]},
                                    {"name": "ci-deploy", "role": "deployer", "subjects": [{"kind": "ServiceAccount", "namespace": "ci", "name": "pipeline"}]},
                                    {"name": "devs-view", "role": "view-pods", "subjects": [{"kind": "Group", "name": "developers"}]}],
            "rolebindings": [{"namespace": "billing", "name": "billing-reads-own", "role": "read-billing-secrets", "subjects": [{"kind": "ServiceAccount", "namespace": "billing", "name": "billing"}]}]}
    ev.write("k8-03", "export/rbac.json", json.dumps(rbac, indent=1))
    ev.write("k8-03", "rbac_notes.txt", "A ClusterRoleBinding grants a ClusterRole in every namespace. A RoleBinding grants a Role in one namespace.\n"
                                        "resources [\"*\"] matches every resource type, including secrets. resourceNames limits a rule to named objects.\n")
    ev.write("k8-03", "README.txt", "A simplified, synthetic RBAC export of a fictional cluster (JSON, like kubectl get -o json; no cluster here).\n"
                                    "Which service account can read every secret in every namespace? Flag: MOBSEC{<namespace>/<name>}.\n")
    ev.lab(id="k8-03", title=T("Who can read the secrets?", "Qui peut lire les secrets ?"), mode="semi-guided", level=5, skills=["containers"], tools=["jq"], minutes=15,
           domain="kubernetes", env="files", concepts=["rbac", "clusterrolebinding", "wildcards", "least_privilege"],
           objective=T("Follow RBAC bindings to roles and rules, and find an identity with far more access than it needs.",
                       "Suis les liaisons RBAC jusqu'aux rôles et règles, et trouve une identité avec bien plus d'accès que nécessaire."),
           steps=T(["Read rbac_notes.txt", "For each binding: which subjects, which role, cluster-wide or one namespace?", "Which role's rules match secrets with get or list, everywhere?"],
                   ["Lis rbac_notes.txt", "Pour chaque liaison : quels sujets, quel rôle, tout le cluster ou un namespace ?", "Quel rôle correspond aux secrets en get ou list, partout ?"]),
           hints=T(["Two things decide reach: the role's rules and the binding's scope.", "A wildcard resource includes secrets.", "The billing service reads one named secret in its own namespace: fine."],
                   ["Deux choses décident de la portée : les règles du rôle et la portée de la liaison.", "Une ressource joker inclut les secrets.", "Le service billing lit un secret nommé dans son namespace : correct."]),
           solution=T("metrics-all allows get/list/watch on resources [\"*\"], and the ClusterRoleBinding metrics gives it to monitoring/metrics-reader in every namespace: the metrics collector can read every Secret in the cluster. billing reads only its own named secret via a namespaced RoleBinding (least privilege done right); pipeline can update deployments cluster-wide (worth reviewing, but not secrets); developers can only view pods. Fix: give the collector a role listing only the metrics resources it needs, bound where needed.",
                      "metrics-all autorise get/list/watch sur resources [\"*\"], et la ClusterRoleBinding metrics le donne à monitoring/metrics-reader dans tous les namespaces : le collecteur de métriques peut lire tous les Secrets. billing ne lit que son secret nommé via une RoleBinding (moindre privilège réussi) ; pipeline peut modifier les deployments partout (à revoir, mais pas les secrets). Correction : un rôle qui liste seulement les ressources de métriques utiles."),
           flag="MOBSEC{monitoring/metrics-reader}")


def k8s_paths():
    export = {
        "pods": [{"namespace": "frontend", "name": "web-7d9", "serviceAccount": "web-sa", "exposed": "internet (ingress)"},
                 {"namespace": "payments", "name": "pay-api-5c1", "serviceAccount": "pay-sa", "mounts_secrets": ["payment-keys"]},
                 {"namespace": "monitoring", "name": "agent-2", "serviceAccount": "agent-sa"}],
        "rbac": [{"subject": "frontend/web-sa", "namespace": "payments", "resources": ["pods"], "verbs": ["create", "get"], "note": "added for a debug job in March"},
                 {"subject": "monitoring/agent-sa", "namespace": "*", "resources": ["pods", "nodes"], "verbs": ["get", "list"]},
                 {"subject": "payments/pay-sa", "namespace": "payments", "resources": ["secrets"], "verbs": ["get"], "resourceNames": ["payment-keys"]}],
        "networkpolicies": [{"namespace": "payments", "name": "allow-from-frontend", "allows": "ingress from namespace frontend on 8080"}],
        "notes": "Anyone who can create a pod in a namespace can mount that namespace's secrets into it."}
    ev.write("k8-04", "export/cluster.json", json.dumps(export, indent=1))
    ev.write("k8-04", "README.txt", "A synthetic export of a fictional cluster (no live cluster). The internet-facing web pod is assumed compromised.\n"
                                    "Which identity's permission must go first to protect the payment keys? Flag: MOBSEC{<namespace>/<name>}.\n")
    ev.lab(id="k8-04", title=T("One permission too many", "Une permission de trop"), mode="unguided", level=7, skills=["containers"], tools=["jq"], minutes=20,
           domain="kubernetes", env="files", concepts=["rbac_pod_create", "secret_mounting", "network_policy", "attack_surface"],
           objective=T("Combine workloads, RBAC and network policies to find how an exposed workload could reach another namespace's secrets.",
                       "Combine charges, RBAC et politiques réseau pour trouver comment une charge exposée pourrait atteindre les secrets d'un autre namespace."),
           steps={}, hints=T(["Start from the exposed workload: what identity does it run as, and what can that identity do?",
                              "Creating a pod is more powerful than it sounds.", "The network policy is not the weakest link here."],
                             ["Pars de la charge exposée : sous quelle identité tourne-t-elle, et que peut faire cette identité ?",
                              "Créer un pod est plus puissant qu'il n'y paraît.", "La politique réseau n'est pas le maillon faible ici."]),
           solution=T("The internet-facing pod web-7d9 runs as frontend/web-sa, which may create pods in the payments namespace (a leftover from a March debug job). A pod created there can mount payment-keys, so a web compromise reaches the payment keys without touching the payments API. The network policy only allows traffic from frontend on 8080, which is normal; the agent's cluster-wide read of pods and nodes does not include secrets. Fix: remove web-sa's create-pods permission in payments (then enforce admission rules on which service accounts and secrets new pods may use).",
                      "Le pod exposé web-7d9 tourne sous frontend/web-sa, qui peut créer des pods dans le namespace payments (un reste d'une tâche de débogage de mars). Un pod créé là peut monter payment-keys : une compromission du web atteint les clés de paiement sans toucher l'API. La politique réseau n'autorise que frontend sur 8080, ce qui est normal ; la lecture des pods et nœuds par l'agent n'inclut pas les secrets. Correction : retirer à web-sa la création de pods dans payments."),
           flag="MOBSEC{frontend/web-sa}")


POLICY_CHECK = r'''#!/usr/bin/env python3
"""Checks the JSON files in fixed/ against the review's policy (a subset of the Kubernetes 'restricted'
pod security profile, RBAC and network rules) and prints a code when every check passes. It reads
files only: there is no cluster."""
import hashlib, json
LAB = "k8-05"
d = json.load(open("fixed/deployments.json")); r = json.load(open("fixed/rbac.json")); n = json.load(open("fixed/networkpolicies.json"))
cs = [(dep["name"], c) for dep in d for c in dep["containers"]]
checks = [
    ("no privileged container", not any(c.get("securityContext", {}).get("privileged") for _, c in cs)),
    ("every container runs as non-root", all(c.get("securityContext", {}).get("runAsNonRoot") for _, c in cs)),
    ("no hostPath volume", not any(v.get("hostPath") for dep in d for v in dep.get("volumes", []))),
    ("no application service account bound to cluster-admin", not any(b["role"] == "cluster-admin" and not b["subject"].startswith("kube-system/") for b in r)),
    ("every application namespace has a default-deny policy", all(any(p["namespace"] == ns and p.get("default_deny") for p in n) for ns in {dep["namespace"] for dep in d})),
    ("the shop still accepts traffic from the ingress", any(p["namespace"] == "shop" and p.get("allow_from") == "ingress" for p in n)),
]
for name, ok in checks:
    print(f"{'ok ' if ok else 'FAIL'}  {name}")
results = [ok for _, ok in checks]
print("verification code:", hashlib.sha256(f"{LAB}:{json.dumps(results)}".encode()).hexdigest()[:12]) if all(results) else print("not yet")
'''


def k8s_assessment():
    deps = [{"namespace": "shop", "name": "storefront", "containers": [{"name": "web", "securityContext": {"runAsNonRoot": True}}]},
            {"namespace": "shop", "name": "image-resizer", "containers": [{"name": "resizer", "securityContext": {"privileged": True}}], "volumes": [{"name": "host", "hostPath": "/"}]},
            {"namespace": "orders", "name": "orders-api", "containers": [{"name": "api", "securityContext": {"runAsNonRoot": True}}]}]
    rbac = [{"subject": "shop/resizer-sa", "role": "cluster-admin", "note": "granted to make the resizer 'just work'"},
            {"subject": "kube-system/controller", "role": "cluster-admin"},
            {"subject": "orders/orders-sa", "role": "orders-reader"}]
    netpols = [{"namespace": "shop", "name": "allow-ingress", "allow_from": "ingress"}, {"namespace": "orders", "name": "default-deny", "default_deny": True}]
    for name, data in (("deployments", deps), ("rbac", rbac), ("networkpolicies", netpols)):
        ev.write("k8-05", f"export/{name}.json", json.dumps(data, indent=1))
        ev.write("k8-05", f"fixed/{name}.json", json.dumps(data, indent=1))
    ev.write("k8-05", "policy_check.py", POLICY_CHECK)
    ev.write("k8-05", "review_report.md", template("Cluster configuration review", [("Scope and limits", "what was reviewed (exported configuration), what was not (a live cluster)"),
                                                                                    ("Findings", "each finding, evidence and risk, in priority order"), ("Remediation", "the changes made in fixed/"),
                                                                                    ("Verification", "policy_check.py output"), ("Follow-up", "what a live assessment should still check")]))
    ev.write("k8-05", "form_check.py", FORM_CHECK)
    flag = "MOBSEC{k8s_" + code_for("k8-05", [True] * 6) + "}"
    ev.write("k8-05", "README.txt", "A configuration review of a fictional cluster from exported JSON (no cluster runs here). Deliverables: checkpoints in the\n"
                                    "app; review_report.md (python3 form_check.py review_report.md 'Scope and limits' Findings Remediation Verification\n"
                                    "Follow-up); edit fixed/*.json until python3 policy_check.py passes: flag MOBSEC{k8s_<code>}.\n")
    ev.lab(id="k8-05", title=T("Cluster configuration review", "Revue de configuration du cluster"), mode="unguided", level=7, skills=["containers", "privesc"], tools=["jq", "python3"],
           minutes=45, domain="kubernetes", env="files", simulation=True, concepts=["pod_security", "rbac", "network_policy", "remediation_verification", "scope_limits"],
           objective=T("Review exported workloads, RBAC and network policies, prioritise findings, fix the configuration and verify it against policy.",
                       "Revois charges, RBAC et politiques réseau exportées, priorise les constats, corrige la configuration et vérifie-la face à la politique."),
           steps={}, hints=T(["Review in three passes: how workloads run, what their identities may do, what can talk to what.",
                              "One workload combines several of the worst settings, and its identity makes it worse.",
                              "Fix without breaking the storefront's traffic from the ingress; the checker lists what still fails."],
                             ["Revois en trois passes : comment tournent les charges, ce que leurs identités peuvent faire, qui parle à qui.",
                              "Une charge cumule plusieurs des pires réglages, et son identité aggrave tout.",
                              "Corrige sans casser le trafic de la vitrine depuis l'ingress ; le vérificateur liste ce qui échoue encore."]),
           solution=T("image-resizer (namespace shop) runs privileged, as root, with the host's root filesystem mounted (hostPath /), and its service account shop/resizer-sa is bound to cluster-admin: one bug in an image-processing library gives the attacker the node and the whole cluster. The shop namespace also lacks a default-deny network policy (orders has one). Fixes in fixed/: remove privileged and hostPath, set runAsNonRoot, replace cluster-admin with a namespaced role for what the resizer needs, add default-deny in shop while keeping allow-ingress. policy_check.py then passes. Limits: exported configuration only; a live review would also check admission control, node hardening and running pods.",
                      "image-resizer (namespace shop) tourne en privilégié, en root, avec la racine de l'hôte montée (hostPath /), et son compte shop/resizer-sa est lié à cluster-admin : un bogue dans une bibliothèque d'images donne le nœud et tout le cluster. Le namespace shop n'a pas non plus de politique réseau default-deny (orders en a une). Corrections : retirer privileged et hostPath, runAsNonRoot, remplacer cluster-admin par un rôle limité au namespace, ajouter default-deny dans shop en gardant allow-ingress. Limites : configuration exportée seulement."),
           flag=flag,
           stages=[mx.stage("worst", "Which workload is the top priority? (deployment name)", "Quelle charge est la priorité ? (nom du deployment)", ["image-resizer"]),
                   mx.stage("who", "Which service account holds cluster-wide admin rights it should not? (namespace/name)", "Quel compte de service a des droits admin du cluster qu'il ne devrait pas ? (namespace/nom)", ["shop/resizer-sa"]),
                   mx.stage("net", "Which application namespace has no default-deny network policy?", "Quel namespace applicatif n'a pas de politique réseau default-deny ?", ["shop"])])


if __name__ == "__main__":
    build(IDS, [web_to_root, system_assessment, first_manifest, config_secrets, rbac_review, k8s_paths, k8s_assessment])
