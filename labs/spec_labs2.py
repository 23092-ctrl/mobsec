#!/usr/bin/env python3
"""Specialization stages, batch 2: cloud security assessment and cloud defence.

Everything is a simulated, generic cloud account (JSON documents in a provider-neutral format,
audit events with generic names); no real account, no credentials, nothing contacted.

cl-02 effective permissions of roles · cl-03 network exposure + instance metadata + attached role
· cl-04 unguided account review · cl-05 mixed professional simulation shared by both
specializations (find → fix, verified by a policy evaluator → monitor with a rule) · cd-02 identity
misuse in audit events · cd-03 unguided control-plane correlation.

    python3 labs/spec_labs2.py && python3 labs/cases.py
"""
import gzip
import hashlib
import json
import os
import random
import shutil
import tarfile

import evolution_labs as ev
import mixed_labs as mx
import soc_labs as soc

IDS = ("cl-02", "cl-03", "cl-04", "cl-05", "cd-02", "cd-03")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


def iam_effective():
    roles = {
        "billing": {"Statements": [{"Effect": "Allow", "Action": ["storage:GetObject", "storage:PutObject"], "Resource": "bucket/customer-exports/*"}]},
        "ci-deployer": {"Statements": [{"Effect": "Allow", "Action": ["compute:UpdateService", "storage:PutObject"], "Resource": "*"},
                                       {"Effect": "Deny", "Action": ["secrets:*"], "Resource": "*"}]},
        "analytics": {"Statements": [{"Effect": "Allow", "Action": ["*:Get*", "*:List*"], "Resource": "*"}]},
        "support": {"Statements": [{"Effect": "Allow", "Action": ["tickets:*"], "Resource": "*"}]},
    }
    for r, p in roles.items():
        ev.write("cl-02", f"roles/{r}.json", json.dumps(p, indent=1))
    ev.write("cl-02", "rules.txt", "Evaluation (simulated, like most clouds): an explicit Deny wins; otherwise any matching Allow grants;\n"
                                   "otherwise denied. '*' in an action matches any text: 'storage:*' = every storage action, '*:Get*' =\n"
                                   "every Get action of every service. Secrets are read with secrets:GetSecretValue.\n")
    ev.write("cl-02", "README.txt", "Simulated role policies. Only the release pipeline should ever read secrets, and it does not use these roles.\n"
                                    "Which role can read secrets anyway? Flag: MOBSEC{<role>}.\n")
    ev.lab(id="cl-02", title=T("What can this role really do?", "Que peut vraiment faire ce rôle ?"), mode="semi-guided", level=5, skills=["web"], tools=["jq"], minutes=15,
           domain="cloud", env="synthetic", concepts=["effective_permissions", "wildcards", "explicit_deny", "least_privilege"],
           objective=T("Evaluate role policies like the platform does and find an unintended permission hidden in a wildcard.",
                       "Évalue des politiques de rôles comme la plateforme et trouve un droit non voulu caché dans un joker."),
           steps=T(["Read rules.txt: how is a request decided?", "For each role, ask: would secrets:GetSecretValue on * be allowed?", "Watch the wildcards and the Deny"],
                   ["Lis rules.txt : comment une requête est-elle décidée ?", "Pour chaque rôle : secrets:GetSecretValue sur * serait-il autorisé ?", "Attention aux jokers et au Deny"]),
           hints=T(["Write the action you care about in full, then test it against each statement.", "ci-deployer has secrets:* but also an explicit Deny.",
                    "'*:Get*' matches secrets:GetSecretValue."],
                   ["Écris en entier l'action qui t'intéresse, puis teste-la contre chaque déclaration.", "ci-deployer a secrets:* mais aussi un Deny explicite.",
                    "« *:Get* » correspond à secrets:GetSecretValue."]),
           solution=T("Check secrets:GetSecretValue against each role. billing and support have no matching Allow. ci-deployer would be allowed by nothing here and is explicitly denied secrets:*: denied. analytics has Allow *:Get* on every resource, which matches secrets:GetSecretValue: the read-only analytics role can read every secret. Wildcards written for convenience ('read-only = Get and List') silently include sensitive actions. Fix: list the services analytics needs (storage:Get*, logs:Get*) and add an explicit Deny on secrets for every non-pipeline role; use a policy simulator before deploying changes.",
                      "Teste secrets:GetSecretValue contre chaque rôle. billing et support n'ont aucun Allow correspondant. ci-deployer n'en a pas non plus et a un Deny explicite sur secrets:* : refusé. analytics a Allow *:Get* sur toute ressource, qui correspond à secrets:GetSecretValue : le rôle « lecture seule » d'analytics peut lire tous les secrets. Les jokers écrits par commodité incluent en silence des actions sensibles. Correction : lister les services nécessaires (storage:Get*, logs:Get*) et ajouter un Deny explicite sur les secrets pour tout rôle hors pipeline."),
           flag="MOBSEC{analytics}")


def exposure():
    inst = [
        {"id": "i-0a11", "name": "web-1", "public_ip": "203.0.113.10", "security_group": "sg-web", "role": "web-readonly", "metadata": "v2-only"},
        {"id": "i-0b22", "name": "report-gen", "public_ip": "203.0.113.11", "security_group": "sg-open", "role": "reports-admin", "metadata": "v1-and-v2"},
        {"id": "i-0c33", "name": "db-1", "public_ip": None, "security_group": "sg-db", "role": "db-backup", "metadata": "v1-and-v2"},
        {"id": "i-0d44", "name": "bastion", "public_ip": "203.0.113.12", "security_group": "sg-ssh-office", "role": None, "metadata": "v2-only"},
    ]
    sgs = {"sg-web": [{"port": 443, "from": "0.0.0.0/0"}], "sg-open": [{"port": 8080, "from": "0.0.0.0/0"}, {"port": 22, "from": "0.0.0.0/0"}],
           "sg-db": [{"port": 5432, "from": "10.0.0.0/16"}], "sg-ssh-office": [{"port": 22, "from": "192.0.2.0/24"}]}
    roles = {"web-readonly": ["storage:GetObject on bucket/site-assets/*"], "reports-admin": ["storage:* on *", "iam:PassRole on *"],
             "db-backup": ["storage:PutObject on bucket/db-backups/*"]}
    ev.write("cl-03", "instances.json", json.dumps(inst, indent=1))
    ev.write("cl-03", "security_groups.json", json.dumps(sgs, indent=1))
    ev.write("cl-03", "roles.json", json.dumps(roles, indent=1))
    ev.write("cl-03", "notes.txt", "Instance metadata service (simulated): v1 answers any local HTTP request, so a server-side request forgery\n"
                                   "in an app can read the instance role's temporary credentials; v2 requires a session token and blocks that.\n")
    ev.write("cl-03", "README.txt", "A simulated account inventory. Which instance combines: reachable from the internet, an app port, metadata v1,\n"
                                    "and a powerful role? That is the one to fix first. Flag: MOBSEC{<instance id>}.\n")
    ev.lab(id="cl-03", title=T("Exposed, and too powerful", "Exposée, et trop puissante"), mode="semi-guided", level=6, skills=["web", "networking"], tools=["jq"], minutes=20,
           domain="cloud", env="synthetic", concepts=["security_groups", "instance_metadata", "instance_roles", "risk_prioritisation"],
           objective=T("Combine network exposure, metadata settings and attached roles to rank which instance is riskiest.",
                       "Combine exposition réseau, réglages de métadonnées et rôles attachés pour classer l'instance la plus risquée."),
           steps=T(["Which instances have a public address and a rule open to 0.0.0.0/0?", "Which of those still allow metadata v1?", "What can their role do?"],
                   ["Quelles instances ont une adresse publique et une règle ouverte à 0.0.0.0/0 ?", "Lesquelles acceptent encore les métadonnées v1 ?", "Que peut faire leur rôle ?"]),
           hints=T(["Risk in the cloud is usually a combination, not one setting.", "db-1 allows v1 but has no public address; web-1 is public but v2-only.", "One instance is public on an app port, v1, with storage:* and iam:PassRole."],
                   ["Le risque cloud est souvent une combinaison, pas un réglage.", "db-1 accepte v1 mais n'a pas d'adresse publique ; web-1 est public mais en v2 seulement.", "Une instance est publique sur un port applicatif, en v1, avec storage:* et iam:PassRole."]),
           solution=T("web-1 is public on 443 but metadata v2-only and a narrow role. db-1 has v1 but no public address. bastion is reachable only from the office range and has no role. i-0b22 (report-gen) is open to the internet on 8080 and 22, still answers metadata v1, and carries reports-admin (storage:* and iam:PassRole): one request-forgery bug in the report app would hand out credentials able to read every bucket and pass roles. Fix order: require metadata v2, close 22 and restrict 8080, shrink the role. Combining findings into one prioritised risk is the core of a cloud assessment.",
                      "web-1 est public sur 443 mais en v2 seulement avec un rôle étroit. db-1 a v1 mais pas d'adresse publique. bastion n'est joignable que depuis le bureau et n'a pas de rôle. i-0b22 (report-gen) est ouverte à internet sur 8080 et 22, répond encore en v1 et porte reports-admin (storage:* et iam:PassRole) : un seul bogue de falsification de requête dans l'appli donnerait des identifiants capables de lire tous les buckets. Ordre de correction : imposer v2, fermer 22 et restreindre 8080, réduire le rôle."),
           flag="MOBSEC{i-0b22}")


def account_review():
    users = [
        {"user": "amina", "mfa": True, "keys": [{"id": "AK-01", "age_days": 30}], "groups": ["developers"]},
        {"user": "build-bot", "mfa": False, "keys": [{"id": "AK-02", "age_days": 20}], "groups": ["ci"]},
        {"user": "old-migration", "mfa": False, "keys": [{"id": "AK-03", "age_days": 912}], "groups": ["data-migration"]},
        {"user": "bilal", "mfa": True, "keys": [], "groups": ["support"]},
    ]
    groups = {"developers": ["compute:*", "logs:Get*"], "ci": ["storage:PutObject on bucket/artifacts/*"], "data-migration": ["iam:PassRole on role/data-admin", "compute:RunInstance"],
              "support": ["tickets:*"]}
    roles = {"data-admin": ["storage:* on bucket/customer-exports/*", "storage:* on bucket/backups/*"]}
    ev.write("cl-04", "export/users.json", json.dumps(users, indent=1))
    ev.write("cl-04", "export/groups.json", json.dumps(groups, indent=1))
    ev.write("cl-04", "export/roles.json", json.dumps(roles, indent=1))
    ev.write("cl-04", "export/notes.txt", "Simulated account export, read-only. PassRole lets an identity start compute that runs with that role.\n"
                                          "customer-exports holds invoices with personal data.\n")
    ev.write("cl-04", "README.txt", "Before the audit, the security lead wants one name: which single identity, if its credentials leaked,\n"
                                    "would most easily reach the customer data, and why? Flag: MOBSEC{<user>}.\n")
    ev.lab(id="cl-04", title=T("One name before the audit", "Un nom avant l'audit"), mode="unguided", level=7, skills=["web", "privesc"], tools=["jq"], minutes=25,
           domain="cloud", env="synthetic", concepts=["access_keys", "mfa", "pass_role", "privilege_chains"],
           objective=T("Review identities, credentials and indirect permissions to find the shortest route to sensitive data.",
                       "Revois identités, identifiants et droits indirects pour trouver la route la plus courte vers les données sensibles."),
           steps={}, hints=T(["Ask two questions for each identity: how easily can its credentials be abused, and what can it reach directly or indirectly?",
                              "Some permissions grant power through another role.", "An old key without MFA, plus the right to start compute as a data role."],
                             ["Pose deux questions pour chaque identité : avec quelle facilité ses identifiants peuvent-ils être abusés, et que peut-elle atteindre, directement ou non ?",
                              "Certains droits donnent du pouvoir à travers un autre rôle.", "Une vieille clé sans MFA, plus le droit de lancer du calcul avec un rôle de données."]),
           solution=T("old-migration has a 912-day-old access key, no MFA, and is in data-migration, which may pass the data-admin role and run instances: anyone holding that key can start an instance running as data-admin and read customer-exports and backups. Its direct permissions look harmless; the danger is indirect (PassRole). amina has broad compute rights but MFA and a recent key; build-bot can only write artifacts. Fix: delete the key and the user (the migration is over), restrict PassRole to specific roles and principals, alert on key age and on PassRole use.",
                      "old-migration a une clé de 912 jours, pas de MFA, et appartient à data-migration, qui peut passer le rôle data-admin et lancer des instances : qui détient cette clé peut démarrer une instance sous data-admin et lire customer-exports et les sauvegardes. Ses droits directs semblent anodins ; le danger est indirect (PassRole). amina a de larges droits de calcul mais la MFA et une clé récente ; build-bot n'écrit que des artefacts. Correction : supprimer la clé et l'utilisateur, restreindre PassRole, alerter sur l'âge des clés et l'usage de PassRole."),
           flag="MOBSEC{old-migration}")


EVALUATOR = r'''#!/usr/bin/env python3
"""Evaluates a storage policy the way the simulated platform does, for the checks this exercise
needs, and prints a verification code when the policy both closes public access and keeps the
billing role working. The code is derived from the evaluation results, not stored here."""
import hashlib, json, sys
pol = json.load(open(sys.argv[1] if len(sys.argv) > 1 else "fixed_policy.json"))
def allowed(principal, action):
    allow = False
    for s in pol.get("Statement", []):
        p = s.get("Principal")
        who = p == "*" or (isinstance(p, dict) and p.get("Role") == principal)
        acts = s.get("Action") if isinstance(s.get("Action"), list) else [s.get("Action")]
        hit = any(a == action or (a.endswith("*") and action.startswith(a[:-1])) for a in acts)
        if who and hit:
            if s.get("Effect") == "Deny":
                return False
            allow = allow or s.get("Effect") == "Allow"
    return allow
checks = [("anyone reads objects", allowed("anonymous", "storage:GetObject"), False),
          ("billing reads objects", allowed("billing", "storage:GetObject"), True),
          ("billing writes objects", allowed("billing", "storage:PutObject"), True)]
ok = True
for name, got, want in checks:
    print(f"{'ok ' if got == want else 'FAIL'}  {name}: {'allowed' if got else 'denied'} (expected {'allowed' if want else 'denied'})")
    ok &= got == want
if ok:
    print("verification code:", hashlib.sha256(json.dumps([c[1] for c in checks]).encode()).hexdigest()[:10])
else:
    print("not yet: fix the policy and run again")
'''


def purple_cloud():
    policy = {"Statement": [{"Effect": "Allow", "Principal": {"Role": "billing"}, "Action": "storage:*"},
                            {"Effect": "Allow", "Principal": "*", "Action": "storage:GetObject"}]}
    ev.write("cl-05", "evidence/customer-exports.policy.json", json.dumps(policy, indent=1))
    ev.write("cl-05", "evidence/inventory.txt", "customer-exports  invoices with personal data  classification: confidential  owner: billing\n")
    r = random.Random(705)
    audit = []
    for _ in range(40):
        audit.append({"time": soc.hms(soc.DAY + r.randint(8 * 3600, 18 * 3600)), "event": r.choice(["GetObject", "PutObject"]), "user": "billing", "src_ip": "10.0.4.20", "bucket": "customer-exports"})
    audit.append({"time": "09:41:07", "event": "PutBucketPolicy", "user": "dev-chloe", "src_ip": "10.0.7.31", "bucket": "customer-exports", "params": '{"Principal": "*", "Action": "storage:GetObject"}'})
    for k in range(25):
        audit.append({"time": soc.hms(soc.DAY + 13 * 3600 + k * 41), "event": "GetObject", "user": "anonymous", "src_ip": "198.51.100.200", "bucket": "customer-exports"})
    audit.sort(key=lambda e: e["time"])
    ev.write("cl-05", "evidence/audit.jsonl", soc.jl(audit))
    ev.write("cl-05", "check_policy.py", EVALUATOR)
    ev.write("cl-05", "fixed_policy.json", json.dumps(policy, indent=1) + "\n")
    def events(prefix, seed, n_attack):
        rr = random.Random(seed)
        out, n = [], 0
        def add(name, user, params, attack):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + rr.randint(0, 86000), "event": name, "user": user, "bucket": rr.choice(["customer-exports", "site-assets", "backups"]),
                        "params": params, "_attack": attack})
        for _ in range(n_attack):
            add(rr.choice(["PutBucketPolicy", "PutBucketAcl"]), rr.choice(["dev-chloe", "ci-temp"]), '{"Principal": "*"}', True)
        for _ in range(20):
            add("PutBucketPolicy", "infra-automation", '{"Principal": {"Role": "billing"}}', False)
        for _ in range(5):
            add("PutBucketAcl", "infra-automation", '{"Grant": "billing"}', False)
        for _ in range(120):
            add(rr.choice(["GetObject", "PutObject", "ListBuckets"]), rr.choice(["billing", "analytics"]), "{}", False)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("cl-05", events("cl5-d", 71, 4), events("cl5-t", 72, 6),
                              "where event in PutBucketPolicy, PutBucketAcl\nwhere params contains \"Principal\": \"*\"\n")
    ev.write("cl-05", "rule.txt", "title (your rule)\n")
    ev.write("cl-05", "README.txt", "Simulated account. A customer reported that an invoice link worked without signing in.\n"
                                    "1. Investigate evidence/ (policy, inventory, audit events) and answer the checkpoints.\n"
                                    "2. Fix: edit fixed_policy.json so nobody anonymous can read, while billing keeps reading and writing;\n"
                                    "   python3 check_policy.py prints a verification code (a checkpoint) when the fix is right.\n"
                                    "3. Monitor: rule.txt for any policy or ACL change granting Principal \"*\", scored by\n"
                                    "   python3 mdetect.py check rule.txt. Its completion code is the flag.\n")
    good = {"Statement": [policy["Statement"][0]]}
    import hashlib as _h
    vcode = _h.sha256(json.dumps([False, True, True]).encode()).hexdigest()[:10]
    assert json.dumps(good)  # the intended fix: drop the public statement
    ev.lab(id="cl-05", title=T("The invoice link that worked for everyone", "Le lien de facture ouvert à tous"), mode="unguided", level=7, skills=["web", "logs", "detection"],
           tools=["jq", "python3"], minutes=45, domain="cloud", env="synthetic", mixed=True, simulation=True,
           concepts=["public_exposure", "audit_log_investigation", "remediation_verification", "detection_rule", "purple_team"],
           objective=T("Find who exposed the data and who read it, fix the policy with a verified correction, and monitor for the same change.",
                       "Trouve qui a exposé les données et qui les a lues, corrige la politique avec une correction vérifiée, et surveille le même changement."),
           steps={}, hints=T(["The policy shows what is wrong now; the audit events show when it became wrong and what happened next.",
                              "Remove access for anyone without breaking the owner's access: run the checker after each edit.",
                              "Your rule should catch any policy or ACL change that grants access to everyone, not only this bucket."],
                             ["La politique montre ce qui ne va pas ; les événements d'audit montrent quand c'est arrivé et la suite.",
                              "Retire l'accès de tous sans casser celui du propriétaire : lance le vérificateur après chaque modification.",
                              "Ta règle doit attraper tout changement de politique ou d'ACL qui donne accès à tous, pas seulement ce bucket."]),
           solution=T("At 09:41 dev-chloe added a statement giving Principal \"*\" storage:GetObject on customer-exports; from 13:00, 198.51.100.200 downloaded 25 objects anonymously. Fix: delete the public statement and keep billing's (check_policy.py then reports anonymous denied, billing allowed to read and write). Monitor: where event in PutBucketPolicy, PutBucketAcl + where params contains \"Principal\": \"*\". Also: block public access at account level, notify the data-protection officer (personal data was read), review why a developer could change this policy.",
                      "À 09:41, dev-chloe a ajouté une déclaration donnant à Principal \"*\" storage:GetObject sur customer-exports ; dès 13:00, 198.51.100.200 a téléchargé 25 objets sans authentification. Correction : supprimer la déclaration publique et garder celle de billing (check_policy.py indique alors anonyme refusé, billing autorisé en lecture et écriture). Surveillance : where event in PutBucketPolicy, PutBucketAcl + where params contains \"Principal\": \"*\". Aussi : bloquer l'accès public au niveau du compte, prévenir le délégué à la protection des données, revoir pourquoi un développeur pouvait changer cette politique."),
           flag=flag,
           stages=[mx.stage("who", "Which identity made the data public?", "Quelle identité a rendu les données publiques ?", ["dev-chloe"]),
                   mx.stage("read", "Which address read the data without signing in?", "Quelle adresse a lu les données sans connexion ?", ["198.51.100.200"]),
                   mx.stage("fix", "Verification code printed by check_policy.py for your fixed policy", "Code de vérification affiché par check_policy.py pour ta politique corrigée", [vcode])])


def identity_misuse():
    r = random.Random(706)
    ev_ = []
    for _ in range(80):
        u = r.choice(["amina", "bilal", "build-bot"])
        ev_.append({"time": soc.hms(soc.DAY + r.randint(8 * 3600, 18 * 3600)), "event": r.choice(["ListBuckets", "GetObject", "DescribeInstances"]), "user": u, "key": {"amina": "AK-01", "bilal": "AK-07", "build-bot": "AK-02"}[u],
                    "src_ip": "10.0.0.%d" % r.randint(10, 60), "geo": "office"})
    seq = [("02:14:05", "GetCallerIdentity", {}), ("02:14:40", "ListUsers", {}), ("02:15:12", "CreateAccessKey", {"target_user": "amina"}),
           ("02:16:30", "StopLogging", {"trail": "main"}), ("02:17:02", "ListBuckets", {})]
    for t, e, extra in seq:
        ev_.append({"time": t, "event": e, "user": "build-bot", "key": "AK-02", "src_ip": "203.0.113.150", "geo": "unusual-country", **extra})
    ev_.sort(key=lambda x: x["time"])
    ev.write("cd-02", "audit.jsonl", soc.jl(ev_))
    ev.write("cd-02", "README.txt", "Simulated control-plane audit events for one day. Something used a real key in an unusual way. Which identity's key\n"
                                    "was misused, and which other identity did it try to take over? Flag: MOBSEC{<misused identity>_<targeted identity>}.\n")
    ev.lab(id="cd-02", title=T("A key used at night", "Une clé utilisée la nuit"), mode="semi-guided", level=6, skills=["logs", "detection"], tools=["jq"], minutes=20,
           domain="cloud-defense", env="synthetic", concepts=["access_key_misuse", "reconnaissance_calls", "persistence_via_keys", "logging_tampering"],
           objective=T("Recognise stolen-credential use in audit events: unusual origin, reconnaissance, new keys for others, logging turned off.",
                       "Reconnais l'usage d'identifiants volés dans l'audit : origine inhabituelle, reconnaissance, nouvelles clés pour d'autres, journalisation coupée."),
           steps=T(["Group events by key and origin (geo, src_ip): what is unusual?", "Read that key's actions in order", "Which action targets another identity?"],
                   ["Groupe les événements par clé et origine (geo, src_ip) : qu'est-ce qui est inhabituel ?", "Lis les actions de cette clé dans l'ordre", "Quelle action vise une autre identité ?"]),
           hints=T(["A pipeline key normally acts from the office network during the day.", "GetCallerIdentity and ListUsers are 'who am I, who else is here'.", "CreateAccessKey for another user gives the intruder a second way in."],
                   ["Une clé de pipeline agit normalement depuis le bureau en journée.", "GetCallerIdentity et ListUsers, c'est « qui suis-je, qui d'autre est là ».", "CreateAccessKey pour un autre utilisateur donne à l'intrus une seconde entrée."]),
           solution=T("build-bot's key AK-02 is used at 02:14 from 203.0.113.150 (unusual country), not from the office: GetCallerIdentity and ListUsers (reconnaissance), CreateAccessKey for amina (a new key on another identity: persistence and escalation), StopLogging on the main trail (blinding defenders), then ListBuckets. Response: disable AK-02 and the key created for amina, re-enable logging, find where the pipeline key leaked (build logs, repository), rotate secrets. Detections: control-plane calls from new geographies, CreateAccessKey for another user, StopLogging at any time.",
                      "La clé AK-02 de build-bot est utilisée à 02:14 depuis 203.0.113.150 (pays inhabituel), pas depuis le bureau : GetCallerIdentity et ListUsers (reconnaissance), CreateAccessKey pour amina (une nouvelle clé sur une autre identité), StopLogging sur la trace principale (aveugler les défenseurs), puis ListBuckets. Réponse : désactiver AK-02 et la clé créée pour amina, réactiver la journalisation, trouver où la clé du pipeline a fui, changer les secrets."),
           flag="MOBSEC{build-bot_amina}")


def control_plane_case():
    r = random.Random(707)
    ev_ = []
    for _ in range(120):
        ev_.append({"time": soc.hms(soc.DAY + r.randint(7 * 3600, 20 * 3600)), "event": r.choice(["GetObject", "PutObject", "ListBuckets", "DescribeInstances"]),
                    "principal": r.choice(["role/billing", "role/analytics", "user/amina"]), "src_ip": "10.0.%d.%d" % (r.randint(0, 9), r.randint(2, 200)), "bucket": r.choice(["site-assets", "reports", "-"])})
    chain = [("10:02:11", "AssumeRole", "role/vendor-support", "198.51.100.61", "-"), ("10:02:40", "ListBuckets", "role/vendor-support", "198.51.100.61", "-"),
             ("10:03:15", "GetBucketPolicy", "role/vendor-support", "198.51.100.61", "backups"), ("10:04:02", "PutBucketPolicy", "role/vendor-support", "198.51.100.61", "backups")]
    for t, e, p, ip, b in chain:
        ev_.append({"time": t, "event": e, "principal": p, "src_ip": ip, "bucket": b})
    for k in range(40):
        ev_.append({"time": soc.hms(soc.DAY + 10 * 3600 + 400 + k * 13), "event": "GetObject", "principal": "anonymous", "src_ip": "203.0.113.205", "bucket": "backups"})
    ev_.sort(key=lambda x: x["time"])
    ev.write("cd-03", "audit.jsonl", soc.jl(ev_))
    ev.write("cd-03", "README.txt", "One day of simulated control-plane and data events. Nothing alerted. Leadership asks whether anything left the account.\n"
                                    "Flag: MOBSEC{<address that took data>}.\n")
    ev.lab(id="cd-03", title=T("Did anything leave?", "Quelque chose est-il sorti ?"), mode="unguided", level=7, skills=["logs", "detection"], tools=["jq"], minutes=25,
           domain="cloud-defense", env="synthetic", concepts=["event_correlation", "third_party_roles", "policy_change", "data_exfiltration"],
           objective=T("Correlate control-plane and data events into a sequence that explains a data loss.", "Corrèle des événements de contrôle et de données en une séquence qui explique une fuite."),
           steps={}, hints=T(["Separate who changes configuration from who reads data; then look for one leading to the other.", "A principal that is rarely used appears once, from outside, and changes a policy.",
                              "Right after that change, reads of the same bucket come from an address with no identity."],
                             ["Sépare qui change la configuration de qui lit les données ; puis cherche l'un menant à l'autre.", "Un principal rarement utilisé apparaît une fois, depuis l'extérieur, et change une politique.",
                              "Juste après, des lectures du même bucket viennent d'une adresse sans identité."]),
           solution=T("At 10:02 role/vendor-support (a third-party support role) is assumed from 198.51.100.61, lists buckets, reads the backups policy and rewrites it at 10:04. From 10:06, an anonymous principal at 203.0.113.205 performs 40 GetObject calls on backups: the policy change made backups public and the data was taken. No single event is alarming alone; the sequence is. Response: revert the policy, revoke the vendor role's trust until the vendor explains, notify, and add correlation detections (policy change followed by anonymous reads of the same bucket).",
                      "À 10:02, role/vendor-support (rôle de support d'un prestataire) est assumé depuis 198.51.100.61, liste les buckets, lit la politique de backups et la réécrit à 10:04. Dès 10:06, un principal anonyme en 203.0.113.205 fait 40 GetObject sur backups : le changement a rendu backups public et les données sont parties. Aucun événement n'alarme seul ; la séquence oui. Réponse : rétablir la politique, suspendre la confiance du rôle prestataire, notifier, ajouter des corrélations (changement de politique suivi de lectures anonymes du même bucket)."),
           flag="MOBSEC{203.0.113.205}")


def main():
    for d in IDS:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    iam_effective(); exposure(); account_review(); purple_cloud(); identity_misuse(); control_plane_case()
    cat_path = os.path.join(ev.ASSETS, "labs.json")
    cat = json.load(open(cat_path, encoding="utf-8"))
    labs = [m for m in cat["labs"] if m["id"] not in IDS]
    for m in ev.NEW:
        path = os.path.join(ev.ASSETS, "labs", f"{m['id']}.tar.gz")
        with open(path, "wb") as raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as gz, \
                tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as t:
            def clean(info):
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = 0
                return info
            t.add(os.path.join(ev.OUT, m["id"]), arcname=m["id"], filter=clean)
        m["archive"] = f"labs/{m['id']}.tar.gz"
        m["archive_sha256"] = hashlib.sha256(open(path, "rb").read()).hexdigest()
        m["size_kb"] = round(os.path.getsize(path) / 1024, 1)
        labs.append(m)
    labs.sort(key=lambda m: (m["level"], m["id"]))
    with open(cat_path, "w", encoding="utf-8") as fh:
        json.dump({"version": cat.get("version", 1), "labs": labs}, fh, ensure_ascii=False, indent=1)
    print(f"{len(ev.NEW)} cloud labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
