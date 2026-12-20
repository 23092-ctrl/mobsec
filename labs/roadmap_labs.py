#!/usr/bin/env python3
"""Roadmap labs: the foundation and mixed-foundation stage, and a guided beginner lab for each
specialization that had none (Active Directory, cloud, cloud defence, container runtime, red
team, vulnerability research, binary exploitation fundamentals, memory forensics).

All of them are analysis exercises on static or synthetic material: an access matrix, file
permissions and logs, exported directory data, cloud policy documents and audit logs, container
runtime events, an exercise narrative mapped to ATT&CK, a source patch, build hardening reports,
and text output in the style of a memory-analysis tool (no memory image, nothing executed).
Fictional names, reserved addresses, *.example.invalid. Deterministic archives.

    python3 labs/roadmap_labs.py && python3 labs/cases.py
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

IDS = ("fnd-01", "mixf-01", "mixf-02", "mixf-03", "ad-01", "cloud-01", "cdef-01", "crt-01", "rt-01", "vr-01", "bx-01", "md-01")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


def L(**m):
    m.setdefault("steps", {})
    ev.lab(**m)


# ------------------------------------------------------------------ foundations ----

def access_matrix():
    ev.write("fnd-01", "app.md", """# ClinicBook: appointment app (fictional)

Assets: appointment calendar; patients' contact details; **medical notes** (most sensitive).
Roles and what they need:
- patient: book and cancel their own appointments, read their own notes
- receptionist: manage every appointment, update contact details. Never needs medical notes.
- doctor: read and write medical notes of their patients, read the calendar
- admin: manage accounts and roles; no access to medical content
Rule: every role gets the least privilege it needs, nothing more.
""")
    perms = [("patient", "book_own"), ("patient", "read_own_notes"), ("receptionist", "manage_appointments"),
             ("receptionist", "update_contacts"), ("receptionist", "read_medical_notes"), ("doctor", "read_calendar"),
             ("doctor", "read_write_notes_own_patients"), ("admin", "manage_accounts"), ("admin", "assign_roles")]
    ev.write("fnd-01", "permissions.csv", "role,action\n" + "".join(f"{r},{a}\n" for r, a in perms))
    ev.write("fnd-01", "README.txt", "app.md describes the roles; permissions.csv is what the app actually grants.\n"
                                     "One grant breaks the least-privilege rule. Flag: MOBSEC{<role>_<action>}.\n")
    L(id="fnd-01", title=T("Who can do what?", "Qui peut faire quoi ?"), mode="guided", level=1, skills=["linux"], tools=[], minutes=10,
      domain="foundations", env="files", concepts=["least_privilege", "authorization", "assets"],
      objective=T("Compare what each role needs with what it is granted, and find the excess privilege.",
                  "Compare ce dont chaque rôle a besoin avec ce qu'il reçoit, et trouve le privilège en trop."),
      steps=T(["cd /root/labs/fnd-01/files && cat app.md", "cat permissions.csv", "For each grant ask: does app.md say this role needs it?", "MOBSEC{<role>_<action>} for the one that is not needed"],
              ["cd /root/labs/fnd-01/files && cat app.md", "cat permissions.csv", "Pour chaque droit : app.md dit-il que ce rôle en a besoin ?", "MOBSEC{<rôle>_<action>} pour celui qui n'est pas nécessaire"]),
      hints=T(["Start from the most sensitive asset: who can touch it?", "grep notes permissions.csv lists everyone who can read medical notes.", "app.md says receptionists never need medical notes."],
              ["Pars de l'actif le plus sensible : qui peut y toucher ?", "grep notes permissions.csv liste ceux qui lisent les notes médicales.", "app.md dit que l'accueil n'a jamais besoin des notes médicales."]),
      solution=T("Medical notes are the most sensitive asset. Patients read their own, doctors their patients'; the receptionist role is also granted read_medical_notes although app.md says it never needs them. That excess privilege means any receptionist account (or anyone who steals one) can read every patient's notes. Fix: remove the grant and review roles against needs regularly. This is authorization (what you may do), distinct from authentication (who you are).",
                 "Les notes médicales sont l'actif le plus sensible. Les patients lisent les leurs, les médecins celles de leurs patients ; le rôle accueil a aussi read_medical_notes alors que app.md dit qu'il n'en a jamais besoin. Ce privilège en trop permet à tout compte d'accueil (ou à qui le vole) de lire toutes les notes. Correction : retirer ce droit et revoir régulièrement les rôles face aux besoins. C'est l'autorisation (ce que tu peux faire), distincte de l'authentification (qui tu es)."),
      flag="MOBSEC{receptionist_read_medical_notes}")


# ------------------------------------------------------------ mixed foundations ----

def changed_site():
    ev.write("mixf-01", "srv/www/index.html", "<h1>Clinic open on Saturday!</h1>\n<!-- edited by someone at night -->\n", mode=0o666)
    ev.write("mixf-01", "srv/www/about.html", "<h1>About us</h1>\n", mode=0o644)
    ev.write("mixf-01", "var/log/auth.log",
             "Dec 15 08:58:10 web sshd[201]: Accepted publickey for webadmin from 192.0.2.10 port 50001\n"
             "Dec 16 02:10:44 web sshd[388]: Accepted password for intern from 192.0.2.77 port 51544\n"
             "Dec 16 02:14:02 web sshd[388]: session closed for user intern\n")
    ev.write("mixf-01", "home/intern/.bash_history", "ls /srv/www\nls -l /srv/www\necho '<h1>Clinic open on Saturday!</h1>' > /srv/www/index.html\nexit\n")
    ev.write("mixf-01", "home/webadmin/.bash_history", "sudo systemctl reload nginx\nchmod 666 /srv/www/index.html  # quick fix for the deploy script\n")
    ev.write("mixf-01", "README.txt", "The homepage changed overnight; nobody in the web team did it. Find who changed it and the file mode\n"
                                      "that let them. Flag: MOBSEC{<user>-<mode in octal, like 644>}.\n")
    L(id="mixf-01", title=T("The homepage changed overnight", "La page d'accueil a changé cette nuit"), mode="guided", level=3,
      skills=["linux", "permissions", "logs"], tools=[], minutes=15, domain="foundation-mixed", env="files",
      concepts=["file_permissions", "auth_log", "shell_history", "least_privilege"],
      perms=[["srv/www/index.html", "666"]],
      objective=T("Use permissions, login logs and shell history together to explain an unauthorised change.",
                  "Utilise ensemble permissions, journaux de connexion et historique du shell pour expliquer une modification non autorisée."),
      steps=T(["cd /root/labs/mixf-01/files && ls -l srv/www", "Which file can everyone write? (the last three permission letters)", "grep Accepted var/log/auth.log: who logged in at night?",
               "cat home/*/.bash_history: who wrote the file, and who made it writable?"],
              ["cd /root/labs/mixf-01/files && ls -l srv/www", "Quel fichier tout le monde peut-il modifier ? (les trois dernières lettres)", "grep Accepted var/log/auth.log : qui s'est connecté la nuit ?",
               "cat home/*/.bash_history : qui a écrit le fichier, et qui l'a rendu modifiable ?"]),
      hints=T(["Three sources: the file's permissions, who logged in, what they typed.", "rw-rw-rw- is 666: anyone on the machine may write it.", "The night login and the history of the same user tell who; webadmin's history tells why it was possible."],
              ["Trois sources : les permissions du fichier, qui s'est connecté, ce qu'il a tapé.", "rw-rw-rw- vaut 666 : n'importe qui sur la machine peut l'écrire.", "La connexion de nuit et l'historique du même utilisateur disent qui ; celui de webadmin dit pourquoi c'était possible."]),
      solution=T("index.html is rw-rw-rw- (666): every account on the server can write it, unlike about.html (644). auth.log shows intern logging in with a password at 02:10, and intern's history shows the echo into index.html. webadmin made the file world-writable as a 'quick fix'. Root cause: excess permission (not a sophisticated attack); fix: 644 owned by the deploy account, and review why intern can log in to the web server at all.",
                 "index.html est rw-rw-rw- (666) : tous les comptes du serveur peuvent l'écrire, contrairement à about.html (644). auth.log montre intern connecté par mot de passe à 02:10, et son historique montre l'echo vers index.html. webadmin a rendu le fichier modifiable par tous en « correctif rapide ». Cause : une permission en trop (pas une attaque sophistiquée) ; correction : 644 pour le compte de déploiement, et se demander pourquoi intern peut se connecter au serveur web."),
      flag="MOBSEC{intern-666}", mixed=True,
      stages=[mx.stage("mode", "What do the homepage's permissions allow? (octal mode)", "Que permettent les droits de la page d'accueil ? (mode octal)", ["666", "0666", "rw-rw-rw-"]),
              mx.stage("who", "Which account changed it?", "Quel compte l'a modifiée ?", ["intern"]),
              mx.stage("why", "Which account made that change possible?", "Quel compte a rendu ce changement possible ?", ["webadmin"])])


def hosts_override():
    ev.write("mixf-02", "etc/hosts", "127.0.0.1 localhost\n::1 localhost\n203.0.113.66 bank.example.invalid  # added 2026-12-12\n")
    ev.write("mixf-02", "etc/resolv.conf", "nameserver 192.0.2.53\n")
    ev.write("mixf-02", "dns.log", "".join(f"2026-12-14 09:{m:02d}:12 query {d} from 10.0.0.23 -> {ip}\n" for m, d, ip in
                                           [(1, "mail.example.invalid", "192.0.2.25"), (4, "news.example.invalid", "198.51.100.8"), (9, "intranet.example.invalid", "10.0.0.5")]))
    ev.write("mixf-02", "app.log",
             "2026-12-14 09:12:01 banking-app: connecting to bank.example.invalid:443\n"
             "2026-12-14 09:12:01 banking-app: TLS warning: certificate not issued for bank.example.invalid (self-signed)\n"
             "2026-12-14 09:12:07 banking-app: user chose 'continue anyway'\n"
             "2026-12-14 09:12:15 banking-app: login submitted for user=amina\n")
    ev.write("mixf-02", "README.txt", "On laptop 10.0.0.23 the banking app shows a certificate warning since Saturday; amina clicked through it.\n"
                                      "dns.log is the company resolver's log. Where did the app really connect, and why?\n"
                                      "Flag: MOBSEC{<file that decided it>_<address>} (file name without its folder).\n")
    L(id="mixf-02", title=T("The certificate warning", "L'avertissement de certificat"), mode="semi-guided", level=4,
      skills=["networking", "linux", "logs"], tools=[], minutes=15, domain="foundation-mixed", env="files",
      concepts=["name_resolution", "hosts_file", "tls_certificates", "evidence_absence"],
      objective=T("Connect name resolution, a TLS warning and a missing DNS query to explain where an app really connected.",
                  "Relie la résolution de noms, un avertissement TLS et une requête DNS absente pour expliquer où l'app s'est vraiment connectée."),
      steps=T(["Read app.log: which name, which warning, what did the user do?", "Look for that name in dns.log. What does its absence tell you?",
               "How else can a machine turn a name into an address?"],
              ["Lis app.log : quel nom, quel avertissement, qu'a fait l'utilisateur ?", "Cherche ce nom dans dns.log. Que dit son absence ?",
               "Comment une machine peut-elle sinon transformer un nom en adresse ?"]),
      hints=T(["The resolver never saw a query for the bank's name: the answer came from somewhere local.", "Before asking DNS, Linux reads /etc/hosts.", "A certificate not issued for the name means the server is not the real bank."],
              ["Le résolveur n'a jamais vu de requête pour le nom de la banque : la réponse venait d'ailleurs, en local.", "Avant de demander au DNS, Linux lit /etc/hosts.", "Un certificat non émis pour ce nom signifie que le serveur n'est pas la vraie banque."]),
      solution=T("app.log shows a connection to bank.example.invalid with a certificate not issued for that name, then the user continued and logged in. dns.log has no query for that name at all: the laptop never asked the resolver. /etc/hosts contains '203.0.113.66 bank.example.invalid', added on Saturday, which overrides DNS. The credentials went to 203.0.113.66. Lessons: an absent log entry is evidence too; a TLS warning on a known site means stop; remove the hosts entry, reset amina's password, and find out who edited /etc/hosts.",
                 "app.log montre une connexion à bank.example.invalid avec un certificat non émis pour ce nom, puis l'utilisateur a continué et s'est connecté. dns.log n'a aucune requête pour ce nom : la machine n'a jamais interrogé le résolveur. /etc/hosts contient « 203.0.113.66 bank.example.invalid », ajouté samedi, qui passe avant le DNS. Les identifiants sont partis vers 203.0.113.66. Leçons : une entrée absente est aussi une preuve ; un avertissement TLS sur un site connu veut dire stop ; retirer l'entrée, changer le mot de passe d'amina, chercher qui a modifié /etc/hosts."),
      flag="MOBSEC{hosts_203.0.113.66}", mixed=True,
      stages=[mx.stage("absent", "Which name never reached the company resolver?", "Quel nom n'a jamais atteint le résolveur de l'entreprise ?", ["bank.example.invalid"]),
              mx.stage("file", "What answered instead? (file)", "Qu'est-ce qui a répondu à la place ? (fichier)", ["hosts", "/etc/hosts", "etc/hosts"]),
              mx.stage("where", "Where did the login really go? (address)", "Où est vraiment allée la connexion ? (adresse)", ["203.0.113.66"])])


def growing_backup():
    rnd = random.Random(707)
    base = ["/srv/app/config.yml", "/srv/app/data.db", "/home/finance/reports/q4.xlsx", "/home/hr/payroll.csv"]
    for day in range(1, 10):
        rows = [(p, rnd.randint(1000, 90000)) for p in base]
        if day >= 7:
            rows += [("/home/finance/.ssh/id_ed25519", 411), ("/home/hr/.ssh/id_ed25519", 411), ("/root/.ssh/id_ed25519", 399)]
        ev.write("mixf-03", f"manifests/2026-12-{day:02d}.csv", "path,size\n" + "".join(f"{p},{s}\n" for p, s in rows))
    orig = "#!/bin/sh\n# nightly backup\ntar czf /backup/$(date +%F).tgz /srv/app /home/*/reports /home/hr/payroll.csv\n"
    cur = ("#!/bin/sh\n# nightly backup\ntar czf /backup/$(date +%F).tgz /srv/app /home/*/reports /home/hr/payroll.csv /home/*/.ssh /root/.ssh\n"
           "scp -q /backup/$(date +%F).tgz sync@203.0.113.40:/drop/  # offsite copy\n")
    ev.write("mixf-03", "backup.sh", cur)
    ev.write("mixf-03", "backup.sh.git-HEAD", orig)
    ev.write("mixf-03", "README.txt", "The backup volume has grown and the storage team asked why. You have the backup script, the version\n"
                                      "in git, and nine nightly manifests. Flag: MOBSEC{<first day it changed, YYYY-MM-DD>_<where copies go>}.\n")
    L(id="mixf-03", title=T("The backup that grew", "La sauvegarde qui grossit"), mode="unguided", level=5,
      skills=["linux", "programming", "forensics"], tools=[], minutes=20, domain="foundation-mixed", env="files",
      concepts=["scripting_loops", "diffing", "configuration_drift", "data_exfiltration"],
      objective=T("Compare manifests across days and the script against its committed version; explain what changed and why it matters.",
                  "Compare les manifestes jour par jour et le script à sa version enregistrée ; explique ce qui a changé et pourquoi c'est grave."),
      steps={}, hints=T(["Describe what 'normal' looks like first, then find the first day that differs.", "A loop over the manifests (or diff between two days) shows what appeared and when.",
                         "Compare the script with the copy from git: what was added, and where does it send things?"],
                        ["Décris d'abord la normale, puis trouve le premier jour qui diffère.", "Une boucle sur les manifestes (ou un diff entre deux jours) montre ce qui est apparu et quand.",
                         "Compare le script à la copie du dépôt : qu'est-ce qui a été ajouté, et où envoie-t-il les données ?"]),
      solution=T("From 2026-12-07 every manifest contains three private SSH keys (/home/finance/.ssh, /home/hr/.ssh, /root/.ssh) that earlier days do not. diff backup.sh.git-HEAD backup.sh shows two unreviewed additions: the .ssh folders in the tar command, and an scp of each backup to sync@203.0.113.40. The 'growth' is the visible symptom of private keys being collected and copied off-site: configuration drift turned into data exfiltration. Response: stop the job, revoke and replace the keys, block the destination, find who changed the script (it is not in git).",
                 "Dès le 2026-12-07, chaque manifeste contient trois clés SSH privées (/home/finance/.ssh, /home/hr/.ssh, /root/.ssh) absentes avant. diff backup.sh.git-HEAD backup.sh montre deux ajouts non relus : les dossiers .ssh dans tar, et un scp de chaque sauvegarde vers sync@203.0.113.40. La « croissance » est le symptôme visible d'une collecte de clés privées copiées à l'extérieur : une dérive de configuration devenue exfiltration. Réponse : arrêter la tâche, révoquer et remplacer les clés, bloquer la destination, trouver qui a modifié le script (absent du dépôt)."),
      flag="MOBSEC{2026-12-07_203.0.113.40}", mixed=True,
      stages=[mx.stage("when", "First day the saved files changed? (YYYY-MM-DD)", "Premier jour où les fichiers sauvés ont changé ? (AAAA-MM-JJ)", ["2026-12-07"]),
              mx.stage("what", "What started being collected? (a kind of file)", "Qu'est-ce qui a commencé à être collecté ? (un type de fichier)",
                       ["ssh keys", "private keys", "ssh private keys", ".ssh", "ssh", "keys", "id_ed25519", "clés ssh", "clés privées"]),
              mx.stage("where", "Where do the copies go? (address)", "Où vont les copies ? (adresse)", ["203.0.113.40"])])


# ------------------------------------------------------- specialization beginnings ----

def directory_groups():
    groups = {
        "Domain Admins": {"members": ["adm.amina", "IT Support"]},
        "IT Support": {"members": ["bilal", "Printer Operators"]},
        "Printer Operators": {"members": ["svc_print"]},
        "Finance": {"members": ["chloe", "dmitri"]},
        "Remote Desktop Users": {"members": ["Finance", "bilal"]},
    }
    users = {u: {"enabled": True, "description": d} for u, d in
             [("adm.amina", "Tier-0 admin account"), ("bilal", "IT support technician"), ("svc_print", "Print server service account, password set 2019"),
              ("chloe", "Finance"), ("dmitri", "Finance")]}
    ev.write("ad-01", "export/groups.json", json.dumps(groups, indent=1))
    ev.write("ad-01", "export/users.json", json.dumps(users, indent=1))
    ev.write("ad-01", "README.txt", "A synthetic, read-only export of a small directory (no live domain). Groups can contain users and\n"
                                    "other groups. Which account has Domain Admin rights it should never have? Flag: MOBSEC{<account>}.\n")
    L(id="ad-01", title=T("Who is really an admin?", "Qui est vraiment admin ?"), mode="guided", level=5, skills=["linux"], tools=["jq"], minutes=15,
      domain="active-directory", env="synthetic", concepts=["group_nesting", "effective_membership", "tiering", "service_accounts"],
      objective=T("Expand nested group membership in a directory export and find an account with unintended domain-admin rights.",
                  "Déplie l'appartenance aux groupes imbriqués d'un export d'annuaire et trouve un compte aux droits d'admin du domaine non voulus."),
      steps=T(["cd /root/labs/ad-01/files && jq . export/groups.json", "List the direct members of Domain Admins", "For each member that is a group, list its members too, and repeat",
               "Compare each effective admin with users.json: who should not be there?"],
              ["cd /root/labs/ad-01/files && jq . export/groups.json", "Liste les membres directs de Domain Admins", "Pour chaque membre qui est un groupe, liste ses membres, et recommence",
               "Compare chaque admin effectif avec users.json : qui ne devrait pas y être ?"]),
      hints=T(["Membership is transitive: a member of a member is a member.", "Domain Admins → IT Support → Printer Operators → …", "A service account with an old password and admin rights is a classic attack path."],
              ["L'appartenance est transitive : le membre d'un membre est membre.", "Domain Admins → IT Support → Printer Operators → …", "Un compte de service au vieux mot de passe avec des droits admin est un chemin d'attaque classique."]),
      solution=T("Domain Admins contains adm.amina and the group IT Support; IT Support contains bilal and the group Printer Operators; Printer Operators contains svc_print. So svc_print, a print service account whose password dates from 2019, is effectively a Domain Admin through two levels of nesting, and so is bilal, a technician who should use a separate admin account. Remediation: remove Printer Operators from IT Support and IT Support from Domain Admins, keep Tier-0 groups to dedicated admin accounts, rotate svc_print. This is what attack-path tools compute at scale.",
                 "Domain Admins contient adm.amina et le groupe IT Support ; IT Support contient bilal et le groupe Printer Operators ; Printer Operators contient svc_print. Donc svc_print, un compte de service d'impression au mot de passe de 2019, est admin du domaine par deux niveaux d'imbrication, tout comme bilal, technicien qui devrait avoir un compte admin séparé. Correction : retirer ces imbrications, réserver les groupes Tier-0 aux comptes admin dédiés, changer le mot de passe de svc_print. C'est ce que les outils de chemins d'attaque calculent à grande échelle."),
      flag="MOBSEC{svc_print}")


def bucket_policies():
    pol = {
        "reports-internal": {"Statement": [{"Effect": "Allow", "Principal": {"Role": "analytics"}, "Action": "storage:GetObject"}]},
        "website-assets": {"Statement": [{"Effect": "Allow", "Principal": "*", "Action": "storage:GetObject", "Condition": {"PathPrefix": "public/"}}]},
        "customer-exports": {"Statement": [{"Effect": "Allow", "Principal": {"Role": "billing"}, "Action": "storage:*"},
                                           {"Effect": "Allow", "Principal": "*", "Action": "storage:GetObject"}]},
    }
    for b, p in pol.items():
        ev.write("cloud-01", f"policies/{b}.json", json.dumps(p, indent=1))
    ev.write("cloud-01", "inventory.txt", "reports-internal   internal reports        classification: internal\n"
                                          "website-assets     images for the website  classification: public\n"
                                          "customer-exports   customer invoices (PII) classification: confidential\n")
    ev.write("cloud-01", "README.txt", "Simulated storage policies (a generic, cloud-like format; not a real account). Which bucket exposes\n"
                                       "confidential data to anyone? Flag: MOBSEC{<bucket>}.\n")
    L(id="cloud-01", title=T("Who can read this bucket?", "Qui peut lire ce bucket ?"), mode="guided", level=5, skills=["web"], tools=["jq"], minutes=15,
      domain="cloud", env="synthetic", concepts=["shared_responsibility", "resource_policy", "public_access", "data_classification"],
      objective=T("Read storage access policies against a data inventory and find confidential data exposed to everyone.",
                  "Lis des politiques d'accès au stockage face à un inventaire et trouve des données confidentielles exposées à tous."),
      steps=T(["cd /root/labs/cloud-01/files && cat inventory.txt", "jq . policies/*.json: which statements have Principal \"*\"?", "Is that public access expected for that bucket's classification?"],
              ["cd /root/labs/cloud-01/files && cat inventory.txt", "jq . policies/*.json : quelles déclarations ont Principal \"*\" ?", "Cet accès public est-il attendu pour la classification du bucket ?"]),
      hints=T(["Principal \"*\" means anyone, signed in or not.", "Two buckets have a \"*\" statement; one is meant to be public.", "Look for the extra statement next to a legitimate one."],
              ["Principal \"*\" veut dire n'importe qui, connecté ou non.", "Deux buckets ont une déclaration \"*\" ; l'un doit être public.", "Cherche la déclaration en trop à côté d'une légitime."]),
      solution=T("website-assets allows anyone to read objects under public/, which matches its 'public' classification. customer-exports, classified confidential (invoices with personal data), has a correct statement for the billing role and a second one granting storage:GetObject to Principal \"*\": anyone on the internet can read every invoice. Fix: delete that statement, block public access at account level, and alert on policy changes (see the cloud defence lab). In a real cloud the provider secures the platform; access policies are the customer's side of shared responsibility.",
                 "website-assets autorise la lecture sous public/ à tous, conforme à sa classification « public ». customer-exports, confidentiel (factures avec données personnelles), a une déclaration correcte pour billing et une seconde donnant storage:GetObject à Principal \"*\" : tout internet peut lire chaque facture. Correction : supprimer cette déclaration, bloquer l'accès public au niveau du compte, alerter sur les changements de politique. Dans un vrai cloud, le fournisseur sécurise la plateforme ; les politiques d'accès sont la part du client."),
      flag="MOBSEC{customer-exports}")


def cloud_audit():
    def events(prefix, seed, n_attack):
        r = random.Random(seed)
        out, n = [], 0
        def add(name, user, params, attack):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + r.randint(0, 86000), "event": name, "user": user, "params": params, "_attack": attack})
        for _ in range(n_attack):
            add("PutBucketPolicy", r.choice(["dev-chloe", "ci-temp", "svc-old"]), '{"Principal": "*", "Action": "storage:GetObject"}', True)
        for _ in range(12):
            add("PutBucketPolicy", "infra-automation", '{"Principal": {"Role": "analytics"}, "Action": "storage:GetObject"}', False)
        for _ in range(4):
            add("PutBucketPolicy", "infra-automation", '{"Principal": "*", "Action": "storage:GetObject", "Condition": {"PathPrefix": "public/"}}', False)
        for _ in range(150):
            add(r.choice(["GetObject", "ListBuckets", "AssumeRole", "PutObject"]), r.choice(["analytics", "billing", "dev-chloe"]), "{}", False)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("cdef-01", events("d", 31, 4), events("t", 32, 6),
                              'where event == PutBucketPolicy\nwhere params contains "Principal": "*"\nwhere params !contains PathPrefix\n')
    ev.write("cdef-01", "rule.txt", "title Storage made public\nwhere event == PutBucketPolicy\n")
    ev.write("cdef-01", "README.txt", "Simulated cloud audit log (generic fields: event, user, params). Write a rule that alerts when a\n"
                                      "storage policy is changed to let anyone read everything; the website's public/ prefix is approved.\n"
                                      "python3 mdetect.py check rule.txt ; the completion code is the flag.\n")
    L(id="cdef-01", title=T("Watch the control plane", "Surveiller le plan de contrôle"), mode="guided", level=6, skills=["logs", "detection"], tools=["python3"], minutes=20,
      domain="cloud-defense", env="synthetic", concepts=["cloud_audit_log", "control_plane", "policy_change_detection"],
      objective=T("Detect storage policies that make data public, without alerting on the approved public prefix.",
                  "Détecte les politiques de stockage qui rendent des données publiques, sans alerter sur le préfixe public approuvé."),
      steps=T(["cd /root/labs/cdef-01/files && python3 mdetect.py check rule.txt", "Read a false positive with explain: what makes it acceptable?",
               "Add a where clause on params for \"Principal\": \"*\"", "Exclude the approved case (the public/ prefix condition); check again"],
              ["cd /root/labs/cdef-01/files && python3 mdetect.py check rule.txt", "Lis un faux positif avec explain : qu'est-ce qui le rend acceptable ?",
               "Ajoute une clause where sur params pour \"Principal\": \"*\"", "Exclus le cas approuvé (la condition sur public/) ; revérifie"]),
      hints=T(["Every policy change is not an incident: what makes one dangerous?", "params is text: contains works on it, quotes included.", "Approved public changes carry a PathPrefix condition."],
              ["Tout changement de politique n'est pas un incident : qu'est-ce qui en rend un dangereux ?", "params est du texte : contains fonctionne dessus, guillemets compris.", "Les changements publics approuvés ont une condition PathPrefix."]),
      solution=T("Cloud audit logs record control-plane actions (who changed what configuration). The starting rule alerts on every PutBucketPolicy, including the automation's routine role grants. The risky change grants Principal \"*\" without a path restriction: where event == PutBucketPolicy, where params contains \"Principal\": \"*\", where params !contains PathPrefix. In production also alert on the account-level public-access block being turned off, and route alerts to the owner of the bucket.",
                 "Les journaux d'audit cloud enregistrent les actions du plan de contrôle (qui a changé quelle configuration). La règle de départ alerte sur chaque PutBucketPolicy, y compris les droits de routine. Le changement risqué donne Principal \"*\" sans restriction de chemin : where event == PutBucketPolicy, where params contains \"Principal\": \"*\", where params !contains PathPrefix. En production, alerte aussi sur la désactivation du blocage d'accès public au niveau du compte."),
      flag=flag)


def runtime_events():
    def events(prefix, seed, n_attack):
        r = random.Random(seed)
        out, n = [], 0
        def add(container, env_, proc, parent, attack):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + r.randint(0, 86000), "container": container, "env": env_, "process": proc, "parent": parent, "_attack": attack})
        for _ in range(n_attack):
            add(r.choice(["payments-api-7f", "web-frontend-2c"]), "prod", r.choice(["sh", "bash"]), r.choice(["node", "java", "python3"]), True)
        for _ in range(40):
            add(r.choice(["payments-api-7f", "web-frontend-2c"]), "prod", r.choice(["node", "java", "python3"]), "containerd-shim", False)
        for _ in range(25):
            add("ci-runner-91", "ci", r.choice(["sh", "bash"]), r.choice(["make", "node"]), False)
        for _ in range(10):
            add("payments-api-7f", "prod", "sh", "containerd-shim", False)  # the image's entrypoint is a shell script
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("crt-01", events("d", 41, 3), events("t", 42, 5),
                              "where env == prod\nwhere process in sh, bash\nwhere parent != containerd-shim\n")
    ev.write("crt-01", "rule.txt", "title Shell in a container\nwhere process in sh, bash\n")
    ev.write("crt-01", "README.txt", "Synthetic container runtime events. A shell started inside a production container by the application\n"
                                     "process is suspicious; CI containers run shells all day, and one production image starts through a\n"
                                     "shell script. python3 mdetect.py check rule.txt ; the completion code is the flag.\n")
    L(id="crt-01", title=T("A shell in the container", "Un shell dans le conteneur"), mode="guided", level=6, skills=["containers", "detection"], tools=["python3"], minutes=20,
      domain="container-runtime", env="synthetic", concepts=["runtime_telemetry", "container_baseline", "process_lineage"],
      objective=T("Detect shells spawned by applications inside production containers, not by CI or the entrypoint.",
                  "Détecte les shells lancés par les applications dans les conteneurs de production, pas par la CI ni le point d'entrée."),
      steps=T(["cd /root/labs/crt-01/files && python3 mdetect.py check rule.txt", "Which false positives come from CI? Which from the entrypoint?",
               "Restrict to production, then exclude the container runtime as parent", "Check again; submit the completion code"],
              ["cd /root/labs/crt-01/files && python3 mdetect.py check rule.txt", "Quels faux positifs viennent de la CI ? Lesquels du point d'entrée ?",
               "Restreins à la production, puis exclus le runtime comme parent", "Revérifie ; soumets le code"]),
      hints=T(["A container normally runs one application; know its usual processes.", "The env field separates production from CI.", "A shell whose parent is the runtime (containerd-shim) is the entrypoint starting; one whose parent is the app is not."],
              ["Un conteneur fait normalement tourner une application ; connais ses processus habituels.", "Le champ env sépare la production de la CI.", "Un shell dont le parent est le runtime (containerd-shim) est le démarrage ; un shell dont le parent est l'appli ne l'est pas."]),
      solution=T("Runtime security watches what actually runs inside containers. A production container's baseline is its application process; a shell spawned by node, java or python3 inside it usually means someone is executing commands through the application. Rule: where env == prod, where process in sh, bash, where parent != containerd-shim. CI containers and the shell-script entrypoint are expected. Next steps in a real platform: block exec into production pods, and alert on new outbound connections from the same container.",
                 "La sécurité à l'exécution observe ce qui tourne vraiment dans les conteneurs. La ligne de base d'un conteneur de production est son application ; un shell lancé par node, java ou python3 signifie souvent que quelqu'un exécute des commandes via l'application. Règle : where env == prod, where process in sh, bash, where parent != containerd-shim. La CI et le point d'entrée en script shell sont attendus."),
      flag=flag)


def attack_mapping():
    ev.write("rt-01", "exercise_report.txt",
             "Authorised purple-team exercise, fictional company, 2026-11-20 (summary written by the red team for defenders)\n\n"
             "1. We sent an email with a document attachment to five staff; one opened it.\n"
             "2. The document started a command interpreter that ran our script.\n"
             "3. The script created a scheduled job so our access survived reboots.\n"
             "4. We sent collected test files back over the same channel we used for commands.\n")
    ev.write("rt-01", "attack_subset.csv", "id,technique\nT1566,Phishing\nT1190,Exploit Public-Facing Application\nT1059,Command and Scripting Interpreter\n"
                                           "T1053,Scheduled Task/Job\nT1547,Boot or Logon Autostart Execution\nT1041,Exfiltration Over C2 Channel\nT1567,Exfiltration Over Web Service\n")
    ev.write("rt-01", "README.txt", "Map each numbered step of the exercise report to one ATT&CK technique from attack_subset.csv.\n"
                                    "Flag: MOBSEC{<id1>-<id2>-<id3>-<id4>} in the order of the steps.\n")
    L(id="rt-01", title=T("Map the exercise", "Cartographier l'exercice"), mode="guided", level=5, skills=["soc"], tools=[], minutes=10,
      domain="red-team", env="files", concepts=["attack_framework", "rules_of_engagement", "purple_teaming"],
      objective=T("Translate a red-team exercise narrative into ATT&CK techniques that defenders can act on.",
                  "Traduis le récit d'un exercice red team en techniques ATT&CK exploitables par les défenseurs."),
      steps=T(["cd /root/labs/rt-01/files && cat exercise_report.txt attack_subset.csv", "For each step, pick the technique that describes the behaviour, not the tool",
               "Steps 3 and 4 have look-alike choices: read the wording closely"],
              ["cd /root/labs/rt-01/files && cat exercise_report.txt attack_subset.csv", "Pour chaque étape, choisis la technique qui décrit le comportement, pas l'outil",
               "Les étapes 3 et 4 ont des choix ressemblants : lis bien la formulation"]),
      hints=T(["ATT&CK names adversary behaviours so defenders can check their detection coverage.", "Step 3 is a scheduled job, not a logon autostart.", "Step 4 uses the command channel, not a separate web service."],
              ["ATT&CK nomme les comportements adverses pour que les défenseurs vérifient leur couverture.", "L'étape 3 est une tâche planifiée, pas un démarrage à la connexion.", "L'étape 4 utilise le canal de commande, pas un service web séparé."]),
      solution=T("1 email with an attachment → T1566 Phishing; 2 document starting an interpreter → T1059; 3 scheduled job for persistence → T1053 (not T1547, autostart at boot or logon); 4 data back over the command channel → T1041 (not T1567, a separate web service). Why it matters: a red team plays the adversary in an authorised exercise with rules of engagement; mapping its actions to ATT&CK lets the SOC check, technique by technique, which steps it detected. That shared language is the core of purple teaming.",
                 "1 courriel avec pièce jointe → T1566 Phishing ; 2 document lançant un interpréteur → T1059 ; 3 tâche planifiée pour persister → T1053 (pas T1547, démarrage au boot ou à la connexion) ; 4 données renvoyées par le canal de commande → T1041 (pas T1567, un service web séparé). Pourquoi : une red team joue l'adversaire dans un exercice autorisé avec des règles d'engagement ; relier ses actions à ATT&CK permet au SOC de vérifier, technique par technique, ce qu'il a détecté. Ce langage commun est le cœur du purple teaming."),
      flag="MOBSEC{T1566-T1059-T1053-T1041}")


def patch_review():
    before = """#include <string.h>
/* Copies the user name from a request into a fixed-size record. */
void set_name(struct record *r, const char *name) {
    char buf[32];
    strcpy(buf, name);            /* name comes from the network */
    memcpy(r->name, buf, sizeof buf);
}
"""
    after = """#include <string.h>
/* Copies the user name from a request into a fixed-size record. */
int set_name(struct record *r, const char *name) {
    char buf[32];
    if (strlen(name) >= sizeof buf)
        return -1;                /* reject names that do not fit */
    strcpy(buf, name);
    memcpy(r->name, buf, sizeof buf);
    return 0;
}
"""
    ev.write("vr-01", "before.c", before)
    ev.write("vr-01", "after.c", after)
    ev.write("vr-01", "cwe_list.txt", "CWE-20   Improper Input Validation (very general)\nCWE-787  Out-of-bounds Write (general)\n"
                                      "CWE-121  Stack-based Buffer Overflow (specific)\nCWE-476  NULL Pointer Dereference\nCWE-89   SQL Injection\n")
    ev.write("vr-01", "README.txt", "A vendor shipped this patch without an advisory. Read before.c and after.c (diff -u before.c after.c).\n"
                                    "Which weakness did it fix? Give the most specific CWE in cwe_list.txt: MOBSEC{CWE-<n>}.\n")
    L(id="vr-01", title=T("Read the patch", "Lire le correctif"), mode="guided", level=5, skills=["programming", "reversing"], tools=[], minutes=10,
      domain="vuln-research", env="files", concepts=["patch_diffing", "bug_classes", "cwe", "root_cause"],
      objective=T("Read a security patch, find the root cause it fixes, and classify it precisely.",
                  "Lis un correctif de sécurité, trouve la cause qu'il corrige, et classe-la précisément."),
      steps=T(["cd /root/labs/vr-01/files && diff -u before.c after.c", "What does the new check prevent? Where does the data come from, where does it go?",
               "Where does buf live: on the stack or the heap?", "Pick the most specific CWE that fits"],
              ["cd /root/labs/vr-01/files && diff -u before.c after.c", "Qu'empêche la nouvelle vérification ? D'où viennent les données, où vont-elles ?",
               "Où vit buf : sur la pile ou le tas ?", "Choisis le CWE le plus précis qui convient"]),
      hints=T(["A fix is a map to the bug: look at what it now refuses.", "strcpy copies until the end of the string, whatever the size of the destination.", "buf is a local array: it is on the stack."],
              ["Un correctif est une carte du bogue : regarde ce qu'il refuse désormais.", "strcpy copie jusqu'à la fin de la chaîne, quelle que soit la taille de la destination.", "buf est un tableau local : il est sur la pile."]),
      solution=T("Before the patch, a name from the network was copied with strcpy into a 32-byte local array without checking its length; a longer name writes past the end of buf on the stack. The patch rejects names of 32 bytes or more. CWE-20 and CWE-787 are true but general; CWE-121, stack-based buffer overflow, is the most specific. Vulnerability research starts exactly here: reading what a fix changes, finding the root cause, judging severity (network input, memory corruption: high), and checking whether other functions share the pattern.",
                 "Avant le correctif, un nom venu du réseau était copié par strcpy dans un tableau local de 32 octets sans vérifier sa longueur ; un nom plus long écrit au-delà de buf sur la pile. Le correctif refuse les noms de 32 octets ou plus. CWE-20 et CWE-787 sont vrais mais généraux ; CWE-121, débordement de tampon sur la pile, est le plus précis. La recherche de vulnérabilités commence ici : lire ce qu'un correctif change, trouver la cause, juger la gravité, et vérifier si d'autres fonctions ont le même motif."),
      flag="MOBSEC{CWE-121}")


def hardening_report():
    ev.write("bx-01", "checksec.txt",
             "binary          canary  nx   pie  relro\n"
             "web-gateway     yes     yes  yes  full\n"
             "legacy-agent    no      no   no   partial\n"
             "report-builder  yes     yes  yes  full\n")
    ev.write("bx-01", "Makefile", "web-gateway: CFLAGS += -fstack-protector-strong -fPIE -pie -Wl,-z,relro,-z,now\n"
                                  "legacy-agent: CFLAGS += -fno-stack-protector -z execstack -no-pie\n"
                                  "report-builder: CFLAGS += -fstack-protector-strong -fPIE -pie -Wl,-z,relro,-z,now\n")
    ev.write("bx-01", "README.txt", "A hardening review of three programs (a synthetic report in the format of a checksec-style tool).\n"
                                    "Which binary lacks protections, and which ones? Flag: MOBSEC{<binary>_<missing: canary, nx, pie, in that order, joined by ->}.\n")
    L(id="bx-01", title=T("Which protections are missing?", "Quelles protections manquent ?"), mode="guided", level=5, skills=["programming", "reversing"], tools=[], minutes=10,
      domain="binary-exploitation", env="files", concepts=["memory_safety", "stack_canary", "nx", "aslr_pie", "hardening"],
      objective=T("Read a hardening report and build flags, and explain what each missing mitigation would have prevented.",
                  "Lis un rapport de durcissement et les options de compilation, et explique ce que chaque protection manquante aurait empêché."),
      steps=T(["cd /root/labs/bx-01/files && cat checksec.txt Makefile", "Which binary says no for canary, NX and PIE?", "Match each 'no' with the compiler flag that caused it"],
              ["cd /root/labs/bx-01/files && cat checksec.txt Makefile", "Quel binaire dit non pour canary, NX et PIE ?", "Relie chaque « no » à l'option qui l'a causé"]),
      hints=T(["Each column is one mitigation; read the row with the most 'no'.", "-fno-stack-protector, -z execstack and -no-pie switch them off.", "Write the missing ones in the order canary, nx, pie."],
              ["Chaque colonne est une protection ; lis la ligne avec le plus de « no ».", "-fno-stack-protector, -z execstack et -no-pie les désactivent.", "Écris celles qui manquent dans l'ordre canary, nx, pie."]),
      solution=T("legacy-agent is built with -fno-stack-protector (no canary: a stack overflow is not detected before the function returns), -z execstack (no NX: data on the stack can be executed), and -no-pie (fixed addresses: ASLR cannot randomise the program, so addresses are predictable). Mitigations do not remove bugs, they make memory-corruption bugs much harder to turn into code execution. Fix: build like the others, then fix the code itself. Binary exploitation is taught by understanding these layers first; practice belongs in an isolated lab with purpose-built programs.",
                 "legacy-agent est compilé avec -fno-stack-protector (pas de canari : un débordement de pile n'est pas détecté avant le retour), -z execstack (pas de NX : des données sur la pile peuvent être exécutées) et -no-pie (adresses fixes : l'ASLR ne peut pas déplacer le programme). Les protections ne suppriment pas les bogues, elles rendent leur exploitation bien plus difficile. Correction : compiler comme les autres, puis corriger le code. La pratique se fait dans un labo isolé avec des programmes conçus pour."),
      flag="MOBSEC{legacy-agent_canary-nx-pie}")


def memory_listing():
    procs = [(4, 0, "System"), (612, 4, "smss.exe"), (880, 612, "wininit.exe"), (1012, 880, "services.exe"), (1240, 1012, "svchost.exe"),
             (1388, 1012, "svchost.exe"), (2204, 1960, "explorer.exe"), (3116, 2204, "winword.exe"), (3540, 3116, "svchost.exe"),
             (3722, 2204, "chrome.exe"), (3900, 3722, "chrome.exe")]
    ev.write("md-01", "pslist.txt", "PID   PPID  Name\n" + "".join(f"{p:<5} {pp:<5} {n}\n" for p, pp, n in procs))
    ev.write("md-01", "netscan.txt", "PID   Local            Remote               State\n"
                                     "1240  10.0.0.23:49711  192.0.2.10:443       ESTABLISHED\n"
                                     "3900  10.0.0.23:49802  198.51.100.8:443     ESTABLISHED\n"
                                     "3540  10.0.0.23:49855  203.0.113.77:443     ESTABLISHED\n")
    ev.write("md-01", "cmdline.txt", "1240  C:\\Windows\\System32\\svchost.exe -k netsvcs\n"
                                     "3540  C:\\Users\\chloe\\AppData\\Local\\Temp\\svchost.exe\n"
                                     "3116  \"C:\\Program Files\\Office\\winword.exe\" C:\\Users\\chloe\\Downloads\\invoice_8841.docm\n")
    ev.write("md-01", "README.txt", "Text output in the style of a memory-analysis tool (process list, network connections, command lines)\n"
                                    "from a synthetic Windows workstation. No memory image is included. Which process does not belong?\n"
                                    "Flag: MOBSEC{<PID>}.\n")
    L(id="md-01", title=T("What memory remembers", "Ce dont la mémoire se souvient"), mode="guided", level=6, skills=["forensics"], tools=[], minutes=15,
      domain="memory-forensics", env="synthetic", concepts=["process_tree", "parent_child_anomaly", "process_path", "memory_artifacts"],
      objective=T("Use the process tree, command lines and connections from memory to spot a process that only pretends to be legitimate.",
                  "Utilise l'arbre des processus, les lignes de commande et les connexions issus de la mémoire pour repérer un processus qui imite un légitime."),
      steps=T(["cd /root/labs/md-01/files && cat pslist.txt", "Who is the normal parent of svchost.exe on Windows? Check every svchost.exe", "cat cmdline.txt netscan.txt for the odd one"],
              ["cd /root/labs/md-01/files && cat pslist.txt", "Quel est le parent normal de svchost.exe sous Windows ? Vérifie chaque svchost.exe", "cat cmdline.txt netscan.txt pour l'intrus"]),
      hints=T(["Legitimate system processes have a known parent and path.", "svchost.exe is started by services.exe and lives in System32.", "One svchost.exe has a word processor as parent, runs from Temp and talks to an outside address."],
              ["Les processus système légitimes ont un parent et un chemin connus.", "svchost.exe est lancé par services.exe et vit dans System32.", "Un svchost.exe a un traitement de texte pour parent, tourne depuis Temp et parle à une adresse externe."]),
      solution=T("Genuine svchost.exe processes (1240, 1388) have services.exe (1012) as parent and run from System32. PID 3540 is named svchost.exe but its parent is winword.exe (3116), which had just opened a macro document, it runs from the user's Temp folder, and it holds a connection to 203.0.113.77:443. Name masquerading is common; parent, path and network context expose it. Memory analysis shows what was running even if files were deleted; here the outputs are synthetic text, a real investigation would start from a memory image in an isolated analysis environment.",
                 "Les vrais svchost.exe (1240, 1388) ont services.exe (1012) pour parent et tournent depuis System32. Le PID 3540 s'appelle svchost.exe mais son parent est winword.exe (3116), qui venait d'ouvrir un document à macros ; il tourne depuis le dossier Temp de l'utilisatrice et tient une connexion vers 203.0.113.77:443. L'usurpation de nom est courante ; parent, chemin et réseau la trahissent. Ici les sorties sont du texte synthétique ; une vraie enquête partirait d'une image mémoire dans un environnement isolé."),
      flag="MOBSEC{3540}")


def main():
    for d in IDS:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    access_matrix(); changed_site(); hosts_override(); growing_backup()
    directory_groups(); bucket_policies(); cloud_audit(); runtime_events(); attack_mapping(); patch_review(); hardening_report(); memory_listing()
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
    print(f"{len(ev.NEW)} roadmap labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
