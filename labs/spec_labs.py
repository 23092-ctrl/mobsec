#!/usr/bin/env python3
"""Specialization stages, batch 1: Active Directory (developing → professional) and threat
hunting (beginner → professional). Analysis only, on synthetic, read-only exports and telemetry
of fictional organisations (no live directory, nothing executed, reserved addresses).

AD: ad-02 delegation review, ad-03 domain-controller events, ad-04 attack-path reasoning (find the
one relationship whose removal cuts every path), ad-05 professional simulation (mixed: DC events,
network flows, DHCP and ACL export; remediation plan and a detection rule).
Hunting: th-01 first hypothesis (DNS), th-02 stacking (rare executables), th-03 low-and-slow
logins (timing and aggregation), th-04 professional hunt (mixed: intel note, DNS, process events;
hunt report and a detection rule). det-03 (existing) is the advanced stage.

    python3 labs/spec_labs.py && python3 labs/cases.py
"""
import gzip
import hashlib
import json
import os
import random
import shutil
import string
import tarfile

import evolution_labs as ev
import mixed_labs as mx
import soc_labs as soc

IDS = ("ad-02", "ad-03", "ad-04", "ad-05", "th-01", "th-02", "th-03", "th-04")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731
FORM_CHECK = r'''#!/usr/bin/env python3
"""Checks the *form* of a deliverable: every section present and filled (20+ characters).
It cannot judge whether the content is right: the checkpoints and the debrief do that."""
import re, sys
need = sys.argv[2:]
text = open(sys.argv[1], encoding="utf-8").read()
parts = re.split(r"^## ", text, flags=re.M)
body = {p.split("\n", 1)[0].strip(): re.sub(r"<!--.*?-->", "", p.split("\n", 1)[1] if "\n" in p else "", flags=re.S).strip() for p in parts[1:]}
ok = True
for n in need:
    good = len(body.get(n, "")) >= 20
    ok &= good
    print(f"{'ok ' if good else 'MISSING'}  {n}")
print("Complete in form." if ok else "Fill the sections marked MISSING.")
'''


def template(title, sections):
    return f"# {title}\n\n" + "".join(f"## {s}\n<!-- {h} -->\n\n" for s, h in sections)


# ------------------------------------------------------------- Active Directory ----

def delegation():
    acl = [
        {"object": "OU=Staff", "trustee": "Helpdesk", "right": "ResetPassword"},
        {"object": "OU=Staff", "trustee": "HR", "right": "ReadProperty"},
        {"object": "Server Operators", "trustee": "IT Support", "right": "WriteMembers"},
        {"object": "Domain Admins", "trustee": "Interns", "right": "WriteMembers"},
        {"object": "Finance Share", "trustee": "Finance", "right": "GenericWrite"},
        {"object": "OU=Workstations", "trustee": "Desktop Team", "right": "GenericAll"},
    ]
    ev.write("ad-02", "export/acl.json", json.dumps(acl, indent=1))
    ev.write("ad-02", "export/groups.json", json.dumps({"Domain Admins": ["adm.amina"], "Interns": ["l.mensah", "t.okafor"],
                                                         "Helpdesk": ["bilal"], "IT Support": ["chloe"], "Server Operators": [], "Desktop Team": ["dmitri"]}, indent=1))
    ev.write("ad-02", "rights.txt", "ReadProperty   read attributes of the object\nResetPassword  set a new password without knowing the old one\n"
                                    "WriteMembers   add or remove members of a group\nGenericWrite   change most attributes\nGenericAll     full control of the object\n")
    ev.write("ad-02", "policy.md", "Delegation policy (fictional): Helpdesk resets staff passwords; the Desktop Team manages workstations;\n"
                                   "IT Support manages Server Operators; nobody outside tier 0 may change tier-0 groups (Domain Admins).\n")
    ev.write("ad-02", "README.txt", "A read-only, synthetic export of delegated rights (who may change which object). Which group can make\n"
                                    "its own members Domain Admins in one step, against the policy? Flag: MOBSEC{<group>}.\n")
    ev.lab(id="ad-02", title=T("Who can change whom?", "Qui peut modifier qui ?"), mode="semi-guided", level=5, skills=["privesc"], tools=["jq"], minutes=15,
           domain="active-directory", env="synthetic", concepts=["delegation", "acl", "tier0", "write_members"],
           objective=T("Review delegated rights against a policy and find a delegation that leads straight to tier 0.",
                       "Revois les droits délégués face à une politique et trouve une délégation qui mène directement au tier 0."),
           steps=T(["Read policy.md and rights.txt", "jq . export/acl.json: list each trustee, right and object", "Which rights on which objects would let someone gain power over tier 0?"],
                   ["Lis policy.md et rights.txt", "jq . export/acl.json : liste chaque bénéficiaire, droit et objet", "Quels droits sur quels objets donnent du pouvoir sur le tier 0 ?"]),
           hints=T(["Start from the most powerful object and ask who can change it.", "Adding members to a group is giving its rights to anyone you choose.", "Domain Admins should only be changed by tier-0 accounts; one delegation says otherwise."],
                   ["Pars de l'objet le plus puissant et demande-toi qui peut le modifier.", "Ajouter des membres à un groupe, c'est donner ses droits à qui on veut.", "Domain Admins ne doit être modifié que par des comptes tier 0 ; une délégation dit autre chose."]),
           solution=T("Most delegations match the policy (Helpdesk resets staff passwords, the Desktop Team owns workstations). Interns has WriteMembers on Domain Admins: any intern account, or anyone who phishes one, can add itself to Domain Admins in one step. Delegated rights are as powerful as group membership, and they are invisible in a member list, which is why AD reviews read ACLs. Fix: remove the entry, restrict changes to tier-0 groups to tier-0 admins, and alert on membership changes to those groups.",
                      "La plupart des délégations suivent la politique (Helpdesk réinitialise les mots de passe, l'équipe postes gère les postes). Interns a WriteMembers sur Domain Admins : n'importe quel compte stagiaire, ou qui en hameçonne un, peut s'ajouter à Domain Admins en une étape. Les droits délégués sont aussi puissants qu'une appartenance et invisibles dans une liste de membres : c'est pourquoi les revues AD lisent les ACL. Correction : supprimer l'entrée, réserver les changements des groupes tier 0 aux admins tier 0, alerter sur ces changements."),
           flag="MOBSEC{Interns}")


def dc_events():
    rnd = random.Random(503)
    ev_ = []
    users = ["amina", "bilal", "chloe", "dmitri", "elif", "farid", "gloria", "hamid", "irene", "jonas", "k.osei", "svc_backup", "svc_web", "svc_sql"]
    t = soc.DAY + 7 * 3600
    for _ in range(120):  # normal Kerberos activity: AES tickets
        u = rnd.choice(users[:10])
        t += rnd.randint(5, 120)
        ev_.append({"time": soc.hms(t), "event_id": 4768, "account": u, "src_ip": f"10.10.0.{rnd.randint(10, 90)}", "encryption": "AES256", "status": "ok"})
        ev_.append({"time": soc.hms(t + 2), "event_id": 4769, "account": u, "service": rnd.choice(["cifs/fs01", "http/intranet", "ldap/dc01"]), "src_ip": f"10.10.0.{rnd.randint(10, 90)}", "encryption": "AES256", "status": "ok"})
    t0 = soc.DAY + 10 * 3600 + 600  # one account asks for many service tickets with weak encryption
    for i, svc in enumerate(["MSSQLSvc/sql01", "MSSQLSvc/sql02", "http/report", "http/crm", "cifs/backup01", "HOST/web02", "ldap/old-dc", "http/hr", "MSSQLSvc/sql03"]):
        ev_.append({"time": soc.hms(t0 + i * 9), "event_id": 4769, "account": "k.osei", "service": svc, "src_ip": "10.10.0.55", "encryption": "RC4", "status": "ok"})
    t1 = soc.DAY + 2 * 3600  # one password against every account, from one address
    for i, u in enumerate(users):
        ok = u == "svc_backup"
        ev_.append({"time": soc.hms(t1 + i * 4), "event_id": 4768 if ok else 4771, "account": u, "src_ip": "198.51.100.40", "encryption": "AES256" if ok else "-", "status": "ok" if ok else "pre-auth failed"})
    ev_.sort(key=lambda e: e["time"])
    ev.write("ad-03", "dc01_security.jsonl", soc.jl(ev_))
    ev.write("ad-03", "event_ids.txt", "4768  Kerberos ticket-granting ticket (TGT) requested: a sign-in\n4769  Kerberos service ticket requested: access to a service\n"
                                       "4771  Kerberos pre-authentication failed: usually a wrong password\n"
                                       "encryption: AES256 is the modern default; RC4 is legacy and much faster to crack offline.\n")
    ev.write("ad-03", "README.txt", "One day of synthetic domain-controller security events (fictional domain). Two patterns deserve an\n"
                                    "investigation. Flag: MOBSEC{<account asking for many weak service tickets>_<account that one address got into>}.\n")
    ev.lab(id="ad-03", title=T("Read the domain controller's log", "Lire le journal du contrôleur de domaine"), mode="semi-guided", level=6, skills=["logs", "privesc"], tools=["jq"], minutes=20,
           domain="active-directory", env="synthetic", concepts=["kerberos", "event_ids", "password_spraying", "weak_service_tickets"],
           objective=T("Read Kerberos events and find two abnormal patterns: weak service-ticket requests in bulk, and one address trying every account.",
                       "Lis les événements Kerberos et trouve deux schémas anormaux : des demandes de tickets de service faibles en masse, et une adresse qui essaie tous les comptes."),
           steps=T(["cat event_ids.txt: what does each event mean?", "jq -r 'select(.encryption==\"RC4\")' dc01_security.jsonl", "Group failures (4771) by src_ip: does one address try many accounts?", "Did that address get any success?"],
                   ["cat event_ids.txt : que signifie chaque événement ?", "jq -r 'select(.encryption==\"RC4\")' dc01_security.jsonl", "Groupe les échecs (4771) par src_ip : une adresse essaie-t-elle beaucoup de comptes ?", "Cette adresse a-t-elle réussi quelque part ?"]),
           hints=T(["Normal tickets in this domain use AES256: what stands out?", "Many different services, weak encryption, one account, two minutes: tickets requested for offline cracking.", "Count distinct accounts per address among 4771 failures, then look for a 4768 from the same address."],
                   ["Les tickets normaux de ce domaine sont en AES256 : qu'est-ce qui ressort ?", "Beaucoup de services différents, chiffrement faible, un compte, deux minutes : des tickets demandés pour être cassés hors ligne.", "Compte les comptes distincts par adresse parmi les échecs 4771, puis cherche un 4768 de la même adresse."]),
           solution=T("k.osei requests nine service tickets for different services within two minutes, all with RC4. Ordinary users touch a few services with AES. Bulk RC4 service tickets are what an attacker requests to crack service-account passwords offline (an attack known as Kerberoasting); defences are long random service-account passwords (or managed service accounts), disabling RC4, and alerting on this pattern. At 02:00, 198.51.100.40 fails pre-authentication once on each account, seconds apart (password spraying), and gets a TGT for svc_backup. Response: reset svc_backup, find where it was used next, block the address, review k.osei's workstation.",
                      "k.osei demande neuf tickets de service pour des services différents en deux minutes, tous en RC4. Les utilisateurs ordinaires touchent quelques services en AES. Des tickets RC4 en masse, c'est ce qu'un attaquant demande pour casser hors ligne les mots de passe des comptes de service (le Kerberoasting) ; défenses : mots de passe longs et aléatoires (ou comptes de service gérés), RC4 désactivé, alerte sur ce schéma. À 02:00, 198.51.100.40 échoue une fois par compte, à quelques secondes d'écart (pulvérisation), et obtient un TGT pour svc_backup. Réponse : réinitialiser svc_backup, voir où il a servi ensuite, bloquer l'adresse, examiner le poste de k.osei."),
           flag="MOBSEC{k.osei_svc_backup}")


def attack_paths():
    edges = [
        ("j.diallo", "MemberOf", "Sales"), ("Sales", "AdminTo", "WS-SALES-04"), ("adm.amina", "HasSession", "WS-SALES-04"), ("adm.amina", "MemberOf", "Domain Admins"),
        ("svc_report", "HasSession", "WS-SALES-04"), ("svc_report", "MemberOf", "Domain Admins"),
        ("j.diallo", "MemberOf", "VPN Users"), ("VPN Users", "AdminTo", "nothing"),
        ("Helpdesk", "ResetPassword", "j.diallo"), ("Marketing", "AdminTo", "WS-MKT-01"), ("bilal", "HasSession", "WS-MKT-01"),
        ("Sales", "ReadProperty", "OU=Staff"), ("IT Support", "AdminTo", "WS-SALES-04"), ("chloe", "MemberOf", "IT Support"),
    ]
    ev.write("ad-04", "graph/edges.csv", "from,relation,to\n" + "".join(f"{a},{r},{b}\n" for a, r, b in edges))
    ev.write("ad-04", "graph/relations.txt", "MemberOf     the account or group belongs to the group\nAdminTo      members are local administrators of the computer\n"
                                             "HasSession   the account is logged on there; an admin of that computer can take over the session\n"
                                             "ResetPassword, ReadProperty  delegated rights on the object\n")
    ev.write("ad-04", "README.txt", "Monday, j.diallo's account was phished (fictional). This is a synthetic, read-only graph of the directory.\n"
                                    "The security team can change one relationship today. Which one cuts every way from j.diallo to\n"
                                    "Domain Admins? Flag: MOBSEC{<from>_<relation>_<to>}.\n")
    ev.lab(id="ad-04", title=T("Cut one line", "Couper un seul lien"), mode="unguided", level=7, skills=["privesc"], tools=["python3"], minutes=25,
           domain="active-directory", env="synthetic", concepts=["attack_paths", "graph_reasoning", "tiering", "admin_sessions"],
           objective=T("Find every path from a compromised account to tier 0 in a directory graph, and the single relationship whose removal cuts them all.",
                       "Trouve chaque chemin d'un compte compromis vers le tier 0 dans un graphe d'annuaire, et le seul lien dont la suppression les coupe tous."),
           steps={}, hints=T(["Write down where j.diallo can go in one step, then from there, until you reach Domain Admins or a dead end.",
                              "A local admin of a computer can take over the sessions of anyone logged on there.",
                              "Two paths reach tier 0; look for the relationship both of them use."],
                             ["Note où j.diallo peut aller en une étape, puis de là, jusqu'à Domain Admins ou une impasse.",
                              "Un admin local d'un ordinateur peut prendre les sessions de ceux qui y sont connectés.",
                              "Deux chemins atteignent le tier 0 ; cherche le lien qu'ils utilisent tous les deux."]),
           solution=T("j.diallo is in Sales; Sales is local admin of WS-SALES-04; two Domain Admin accounts have sessions there (adm.amina and svc_report), so a Sales account can take over either session: two paths to tier 0. Both run through 'Sales AdminTo WS-SALES-04'; removing that one relationship cuts both (removing one session leaves the other path open, and sessions come back the next time an admin logs on). The deeper fix is tiering: tier-0 accounts must never log on to ordinary workstations. VPN Users and Marketing are dead ends. Attack-path tools compute exactly this for defenders.",
                      "j.diallo est dans Sales ; Sales est admin local de WS-SALES-04 ; deux comptes Domain Admins y ont une session (adm.amina et svc_report), donc un compte Sales peut prendre l'une ou l'autre : deux chemins vers le tier 0. Les deux passent par « Sales AdminTo WS-SALES-04 » ; supprimer ce lien les coupe (retirer une session laisse l'autre chemin, et les sessions reviennent à la prochaine connexion d'un admin). La vraie correction est le tiering : un compte tier 0 ne se connecte jamais sur un poste ordinaire. VPN Users et Marketing sont des impasses."),
           flag="MOBSEC{Sales_AdminTo_WS-SALES-04}")


def ad_simulation():
    rnd = random.Random(505)
    ev_ = []
    t = soc.DAY + 86400 + 8 * 3600
    for _ in range(60):
        t += rnd.randint(20, 200)
        ev_.append({"time": soc.hms(t), "event_id": 4624, "account": rnd.choice(["amina", "bilal", "chloe"]), "src_ip": f"10.20.0.{rnd.randint(10, 40)}", "logon_type": 3})
    t1 = soc.DAY + 86400 + 6 * 3600
    for i, u in enumerate(["amina", "bilal", "chloe", "dmitri", "svc_print", "svc_web", "elif"]):
        ev_.append({"time": soc.hms(t1 + i * 5), "event_id": 4768 if u == "svc_print" else 4771, "account": u, "src_ip": "10.20.0.77"})
    ev_ += [{"time": soc.hms(t1 + 400), "event_id": 4728, "account": "svc_print", "group": "Tier0-Servers", "member_added": "svc_print", "src_ip": "10.20.0.77"},
            {"time": soc.hms(t1 + 460), "event_id": 4624, "account": "svc_print", "src_ip": "10.20.0.77", "logon_type": 3, "target": "DC01"}]
    ev_.sort(key=lambda e: e["time"])
    ev.write("ad-05", "evidence/dc01_security.jsonl", soc.jl(ev_))
    ev.write("ad-05", "evidence/dhcp.log", "".join(f"2026-12-15 05:{m:02d} lease 10.20.0.{ip} -> {h}\n" for m, ip, h in [(1, 12, "WS-FIN-03"), (4, 77, "WS-PRN-02"), (9, 31, "WS-HR-01")]))
    ev.write("ad-05", "evidence/netflow.csv", "time,src,dst,dport,bytes\n" + "".join(f"{soc.hms(t1 + i * 30)},10.20.0.77,10.0.0.10,{p},{rnd.randint(300, 9000)}\n" for i, p in enumerate([88, 88, 389, 445, 389, 445, 135])))
    ev.write("ad-05", "evidence/acl_export.json", json.dumps([{"object": "Tier0-Servers", "trustee": "svc_print", "right": "WriteMembers", "note": "added 2021 for a printer migration"},
                                                                 {"object": "OU=Printers", "trustee": "svc_print", "right": "GenericAll"}], indent=1))
    ev.write("ad-05", "evidence/assets.txt", "10.0.0.10  DC01 (domain controller, tier 0)\nWS-PRN-02  print-queue workstation in the mail room\nTier0-Servers  group with admin rights on DC01 and the backup servers\n")
    ev.write("ad-05", "remediation_plan.md", template("Remediation plan", [("Immediate containment", "what you do in the next hour, and why"),
                                                                           ("Eradication", "remove what the intruder added or changed"),
                                                                           ("Hardening", "the misconfiguration and the policy that prevents it"),
                                                                           ("Monitoring", "the detection you wrote and what it covers"),
                                                                           ("Validation", "how you will check that each step worked")]))
    ev.write("ad-05", "form_check.py", FORM_CHECK)
    def members_events(prefix, seed, n_attack):
        r = random.Random(seed)
        out, n = [], 0
        def add(actor, role, group, attack):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + r.randint(0, 86000), "event_id": r.choice([4728, 4732, 4756]), "actor": actor, "actor_tier": role,
                        "group": group, "_attack": attack})
        for _ in range(n_attack):
            add(r.choice(["svc_print", "svc_web", "chloe"]), r.choice(["service", "staff"]), r.choice(["Tier0-Servers", "Domain Admins", "Backup Operators"]), True)
        for _ in range(25):
            add(r.choice(["adm.amina", "adm.jonas"]), "tier0", r.choice(["Tier0-Servers", "Domain Admins"]), False)
        for _ in range(40):
            add(r.choice(["bilal", "hr-sync"]), r.choice(["staff", "service"]), r.choice(["Sales", "Finance", "VPN Users"]), False)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("ad-05", members_events("ad5-d", 51, 5), members_events("ad5-t", 52, 7),
                              "where group in Tier0-Servers, Domain Admins, Backup Operators\nwhere actor_tier != tier0\n")
    ev.write("ad-05", "rule.txt", "title (your rule)\n")
    ev.write("ad-05", "README.txt", "Tuesday 07:30 (fictional domain). Overnight, an account nobody expected logged on to the domain controller.\n"
                                    "evidence/ holds the DC's security events, network flows, DHCP leases, an ACL export and an asset list.\n"
                                    "Deliverables: the checkpoints in the app; remediation_plan.md (python3 form_check.py remediation_plan.md\n"
                                    "'Immediate containment' Eradication Hardening Monitoring Validation); rule.txt scored by\n"
                                    "python3 mdetect.py check rule.txt. Its completion code is the flag.\n")
    ev.lab(id="ad-05", title=T("Tuesday at the domain controller", "Mardi au contrôleur de domaine"), mode="unguided", level=7, skills=["privesc", "logs", "networking", "detection"],
           tools=["jq", "python3"], minutes=50, domain="active-directory", env="synthetic", mixed=True, simulation=True,
           concepts=["password_spraying", "acl_abuse", "group_membership_change", "remediation_plan", "detection_rule"],
           objective=T("Reconstruct an intrusion into tier 0 from DC events, flows, leases and an ACL export; write the remediation plan and a detection.",
                       "Reconstitue une intrusion dans le tier 0 à partir des événements du DC, des flux, des baux et d'un export d'ACL ; rédige le plan de remédiation et une détection."),
           steps={}, hints=T(["Start from the unexpected logon and walk back: which account, from which address, how did it get rights there?",
                              "The address is a machine: the DHCP log names it. The account's rights are in the ACL export.",
                              "Your rule should catch membership changes to tier-0 groups made by accounts that are not tier 0."],
                             ["Pars de la connexion inattendue et remonte : quel compte, depuis quelle adresse, comment a-t-il obtenu des droits ?",
                              "L'adresse est une machine : le journal DHCP la nomme. Les droits du compte sont dans l'export d'ACL.",
                              "Ta règle doit attraper les changements d'appartenance aux groupes tier 0 faits par des comptes qui ne sont pas tier 0."]),
           solution=T("06:00 10.20.0.77 (WS-PRN-02, per DHCP) fails pre-authentication once on each account and gets a TGT for svc_print (spraying). 06:06 svc_print adds itself to Tier0-Servers (4728); the ACL export shows why: svc_print kept WriteMembers on that group from a 2021 migration. 06:07 svc_print logs on to DC01; the flows show Kerberos, LDAP and SMB from the same host. Plan: disable svc_print and isolate WS-PRN-02 (containment); remove it from Tier0-Servers and review DC01 for changes (eradication); remove the stale delegation, give service accounts long managed passwords (hardening); alert on tier-0 membership changes by non-tier-0 accounts (monitoring: where group in Tier0-Servers, Domain Admins, Backup Operators + where actor_tier != tier0); validate by replaying the events and checking the alert fires.",
                      "06:00 10.20.0.77 (WS-PRN-02 d'après le DHCP) échoue une fois par compte et obtient un TGT pour svc_print (pulvérisation). 06:06 svc_print s'ajoute à Tier0-Servers (4728) ; l'export d'ACL dit pourquoi : svc_print a gardé WriteMembers sur ce groupe depuis une migration de 2021. 06:07 svc_print se connecte à DC01 ; les flux montrent Kerberos, LDAP et SMB depuis la même machine. Plan : désactiver svc_print et isoler WS-PRN-02 ; le retirer de Tier0-Servers et vérifier DC01 ; supprimer la délégation périmée, mots de passe gérés pour les comptes de service ; alerter sur les changements d'appartenance tier 0 par des comptes non tier 0 ; valider en rejouant les événements."),
           flag=flag,
           stages=[mx.stage("host", "Which machine did it come from? (host name)", "De quelle machine est-ce venu ? (nom)", ["WS-PRN-02", "ws-prn-02"]),
                   mx.stage("account", "Which account got into tier 0?", "Quel compte est entré dans le tier 0 ?", ["svc_print"]),
                   mx.stage("why", "Which group change gave it that access? (group name)", "Quel changement de groupe lui a donné cet accès ? (nom du groupe)", ["Tier0-Servers"])])


# --------------------------------------------------------------- threat hunting ----

def rand_label(r, n):
    return "".join(r.choice(string.ascii_lowercase + string.digits) for _ in range(n))


def first_hypothesis():
    r = random.Random(601)
    rows = []
    sites = ["mail.corp.example.invalid", "intranet.corp.example.invalid", "news.example.invalid", "docs.example.invalid", "video.example.invalid", "cdn.example.invalid"]
    for i in range(1, 41):
        h = f"ws-{i:02d}"
        for _ in range(r.randint(40, 90)):
            rows.append((r.randint(0, 36000), h, r.choice(sites), "NOERROR"))
    for _ in range(160):  # the build server: many distinct but readable mirror names
        rows.append((r.randint(0, 36000), "build-01", f"mirror{r.randint(1, 80)}.packages.example.invalid", "NOERROR"))
    for _ in range(400):  # one workstation: random-looking names, almost all non-existent
        rows.append((r.randint(0, 36000), "ws-31", rand_label(r, 14) + ".example.invalid", "NXDOMAIN" if r.random() < 0.97 else "NOERROR"))
    rows.sort()
    ev.write("th-01", "dns.csv", "time,host,query,rcode\n" + "".join(f"{soc.hms(soc.DAY + 8 * 3600 + t)},{h},{q},{c}\n" for t, h, q, c in rows))
    ev.write("th-01", "hypothesis.txt", "Hypothesis: if a machine runs malware that generates domain names, it resolves many never-seen,\n"
                                        "random-looking names in a day, and most of them do not exist (NXDOMAIN).\n")
    ev.write("th-01", "README.txt", "One day of DNS queries (synthetic) from 40 workstations and a build server. Test the hypothesis.\n"
                                    "Flag: MOBSEC{<host>}.\n")
    ev.lab(id="th-01", title=T("Your first hunt", "Ta première chasse"), mode="guided", level=4, skills=["logs", "detection"], tools=[], minutes=15,
           domain="threat-hunting", env="synthetic", concepts=["hypothesis", "baseline", "distinct_count", "nxdomain"],
           objective=T("Turn a hypothesis into a query, test it on DNS data, and separate a real outlier from a benign one.",
                       "Transforme une hypothèse en requête, teste-la sur des données DNS, et sépare une vraie anomalie d'une bénigne."),
           steps=T(["cd /root/labs/th-01/files && cat hypothesis.txt", "Distinct names per host: cut -d, -f2,3 dns.csv | sort -u | cut -d, -f1 | sort | uniq -c | sort -n | tail",
                    "For the top hosts, how many answers are NXDOMAIN? grep ws-XX dns.csv | grep -c NXDOMAIN", "Which outlier fits the hypothesis, and which one has an innocent explanation?"],
                   ["cd /root/labs/th-01/files && cat hypothesis.txt", "Noms distincts par machine : cut -d, -f2,3 dns.csv | sort -u | cut -d, -f1 | sort | uniq -c | sort -n | tail",
                    "Pour les machines en tête, combien de réponses NXDOMAIN ? grep ws-XX dns.csv | grep -c NXDOMAIN", "Quelle anomalie colle à l'hypothèse, et laquelle s'explique innocemment ?"]),
           hints=T(["A hunt starts from a testable hypothesis and the data that could prove it wrong.", "Two hosts stand out by distinct names; only one has mostly non-existent names.",
                    "build-01 resolves many package mirrors with readable names that exist: expected for a build server."],
                   ["Une chasse part d'une hypothèse testable et des données qui pourraient la réfuter.", "Deux machines ressortent par le nombre de noms distincts ; une seule a surtout des noms inexistants.",
                    "build-01 résout beaucoup de miroirs de paquets aux noms lisibles et existants : normal pour un serveur de compilation."]),
           solution=T("Workstations resolve the same 6 names a day. build-01 resolves about 70 distinct mirror names, all existing: a benign outlier explained by its role. ws-31 resolves its usual 6 names plus about 400 random 14-character names, nearly all NXDOMAIN: the signature of a domain-generation algorithm trying names until one answers. The hunt confirms the hypothesis on ws-31 and refutes it for build-01. Next: investigate ws-31, then turn the measure (distinct NXDOMAIN names per host per day) into a detection with a threshold and an exception list.",
                      "Les postes résolvent les mêmes 6 noms par jour. build-01 en résout environ 70, tous existants : une anomalie bénigne expliquée par son rôle. ws-31 résout ses 6 noms habituels plus environ 400 noms aléatoires de 14 caractères, presque tous NXDOMAIN : la signature d'un algorithme de génération de domaines qui essaie jusqu'à ce qu'un nom réponde. La chasse confirme l'hypothèse sur ws-31 et la réfute pour build-01. Ensuite : enquêter sur ws-31, puis transformer la mesure en détection avec un seuil et des exceptions."),
           flag="MOBSEC{ws-31}")


def stacking():
    r = random.Random(602)
    common = ["/usr/sbin/sshd", "/usr/bin/python3", "/usr/sbin/cron", "/usr/bin/bash", "/usr/lib/systemd/systemd-journald", "/usr/sbin/nginx", "/usr/bin/node"]
    rows = []
    for i in range(1, 31):
        h = f"srv-{i:02d}"
        for p in r.sample(common, 5):
            rows.append((h, p, r.randint(1, 300)))
    rows += [("srv-04", "/opt/profiler/bin/perf-agent", 12), ("srv-12", "/usr/local/bin/backup-tool", 3), ("srv-07", "/var/tmp/.cache/kworkerd", 1440)]
    r.shuffle(rows)
    ev.write("th-02", "executions.csv", "host,path,runs_today\n" + "".join(f"{h},{p},{c}\n" for h, p, c in rows))
    ev.write("th-02", "inventory.txt", "srv-04  runs the vendor profiler (/opt/profiler), ticket CHG-881\nsrv-12  backup server (backup-tool)\n")
    ev.write("th-02", "README.txt", "Process executions summarised per host (synthetic, 30 Linux servers). Stack them: what is rare is worth a\n"
                                    "look, but rare is not malicious by itself. Flag: MOBSEC{<host>_<path>} for the one that deserves an incident.\n")
    ev.lab(id="th-02", title=T("The long tail", "La longue traîne"), mode="semi-guided", level=5, skills=["logs", "detection"], tools=[], minutes=15,
           domain="threat-hunting", env="synthetic", concepts=["stacking", "prevalence", "long_tail", "masquerading"],
           objective=T("Stack executions across hosts, review the rare ones, and explain away the benign before escalating the suspicious one.",
                       "Empile les exécutions sur les machines, examine les rares, et écarte les bénignes avant d'escalader la suspecte."),
           steps=T(["Count on how many hosts each path runs", "List the paths seen on a single host", "For each, find a reason it is normal (inventory) or a reason it is not"],
                   ["Compte sur combien de machines chaque chemin tourne", "Liste les chemins vus sur une seule machine", "Pour chacun, trouve une raison qu'il soit normal (inventaire) ou pas"]),
           hints=T(["Stacking = counting how common each value is; attackers hide in the long tail.", "Three paths run on exactly one host; two are in the inventory.",
                    "A name that imitates a kernel thread, in a temporary hidden folder, running all day, is not a vendor tool."],
                   ["Empiler = compter la fréquence de chaque valeur ; les attaquants se cachent dans la longue traîne.", "Trois chemins tournent sur une seule machine ; deux sont dans l'inventaire.",
                    "Un nom qui imite un thread du noyau, dans un dossier temporaire caché, qui tourne toute la journée, n'est pas un outil de l'éditeur."]),
           solution=T("Common binaries run on many servers. Three paths appear on a single host: /opt/profiler/bin/perf-agent on srv-04 and /usr/local/bin/backup-tool on srv-12 are both explained by the inventory. /var/tmp/.cache/kworkerd on srv-07 imitates a kernel worker name (real ones are kernel threads, not files), lives in a hidden folder under /var/tmp and ran 1,440 times today (once a minute). Rare + masquerading name + unusual location + schedule = escalate. Stacking finds candidates; context decides.",
                      "Les binaires courants tournent sur beaucoup de serveurs. Trois chemins n'apparaissent que sur une machine : perf-agent sur srv-04 et backup-tool sur srv-12 s'expliquent par l'inventaire. /var/tmp/.cache/kworkerd sur srv-07 imite le nom d'un thread du noyau (les vrais ne sont pas des fichiers), vit dans un dossier caché sous /var/tmp et a tourné 1 440 fois aujourd'hui (une fois par minute). Rare + nom usurpé + emplacement inhabituel + rythme = escalade. L'empilement trouve des candidats ; le contexte décide."),
           flag="MOBSEC{srv-07_/var/tmp/.cache/kworkerd}")


def low_and_slow():
    r = random.Random(603)
    accounts = [f"user{i:02d}" for i in range(60)]
    rows = []
    week = 7 * 86400
    for k in range(7 * 24):  # one failure per hour, a different account each time, for a week
        rows.append((k * 3600 + r.randint(0, 600), "203.0.113.80", accounts[k % 60], "fail"))
    for _ in range(900):  # people: a few failures then success, from office addresses
        a = r.choice(accounts)
        t = r.randint(0, week)
        src = f"192.0.2.{r.randint(10, 90)}"
        for j in range(r.randint(0, 2)):
            rows.append((t + j * 20, src, a, "fail"))
        rows.append((t + 60, src, a, "ok"))
    for _ in range(30):  # one noisy but benign source: a misconfigured printer retrying one account
        t = r.randint(0, week)
        for j in range(8):
            rows.append((t + j * 5, "10.0.9.12", "scan-to-mail", "fail"))
    rows.sort()
    ev.write("th-03", "auth_week.csv", "time_s,src,account,result\n" + "".join(f"{t},{s},{a},{x}\n" for t, s, a, x in rows))
    ev.write("th-03", "README.txt", "A week of sign-ins (synthetic; time_s = seconds since Monday 00:00). The brute-force rule (10 failures\n"
                                    "in a minute) never fired. Is anyone guessing passwords too slowly to be caught? Flag: MOBSEC{<source address>}.\n")
    ev.lab(id="th-03", title=T("Too slow to alert", "Trop lent pour alerter"), mode="semi-guided", level=5, skills=["logs", "detection"], tools=["python3"], minutes=20,
           domain="threat-hunting", env="synthetic", concepts=["low_and_slow", "aggregation_window", "distinct_accounts", "threshold_evasion"],
           objective=T("Find guessing that stays under a per-minute threshold by aggregating over a longer window and across accounts.",
                       "Trouve des tentatives qui restent sous un seuil par minute en agrégeant sur une fenêtre plus longue et entre comptes."),
           steps=T(["Count failures per source over the whole week", "For the top sources, count distinct accounts and how the failures are spread in time",
                    "Which one looks like a person or a device, and which like deliberate guessing?"],
                   ["Compte les échecs par source sur toute la semaine", "Pour les sources en tête, compte les comptes distincts et la répartition dans le temps",
                    "Laquelle ressemble à une personne ou un appareil, laquelle à des essais délibérés ?"]),
           hints=T(["A rule tuned per minute is blind to one attempt per hour.", "Distinct accounts per source is the key measure: a printer retries one account, people retry their own.",
                    "One source never succeeds, touches dozens of accounts, about once an hour, day and night."],
                   ["Une règle réglée à la minute ne voit pas un essai par heure.", "Les comptes distincts par source sont la bonne mesure : une imprimante réessaie un compte, les gens le leur.",
                    "Une source ne réussit jamais, touche des dizaines de comptes, environ une fois par heure, jour et nuit."]),
           solution=T("203.0.113.80 fails 168 times over the week, once an hour, against 60 different accounts, never succeeding: password guessing paced to stay under the 10-per-minute rule and under account lockout (each account sees about three tries a week). 10.0.9.12 fails more in bursts but always on one service account: a misconfigured printer, fixed by IT, not an attack. Office addresses fail a few times on their own account and then succeed. Lesson: thresholds have blind spots; hunting with a longer window and distinct-entity counts finds what rules miss, and the result becomes a new rule (distinct accounts per source per day).",
                      "203.0.113.80 échoue 168 fois dans la semaine, une fois par heure, sur 60 comptes différents, sans jamais réussir : des essais cadencés pour rester sous la règle de 10 par minute et sous le verrouillage (chaque compte voit environ trois essais par semaine). 10.0.9.12 échoue davantage, par rafales, mais toujours sur un compte de service : une imprimante mal configurée. Les adresses du bureau échouent quelques fois sur leur propre compte puis réussissent. Leçon : les seuils ont des angles morts ; une fenêtre plus longue et le comptage d'entités distinctes trouvent ce que les règles manquent."),
           flag="MOBSEC{203.0.113.80}")


def hunt_simulation():
    r = random.Random(604)
    dns = []
    for i in range(1, 26):
        for _ in range(r.randint(30, 60)):
            dns.append((r.randint(0, 30000), f"ws-{i:02d}", r.choice(["mail.corp.example.invalid", "docs.example.invalid", "news.example.invalid"]), "A"))
    for k in range(180):  # TXT queries with long encoded labels to one domain from one host
        dns.append((600 + k * 160, "ws-19", rand_label(r, 40) + ".t.metrics-sync.example.invalid", "TXT"))
    for _ in range(20):  # benign TXT: mail security lookups with short labels
        dns.append((r.randint(0, 30000), "mail-gw", "_dmarc.partner.example.invalid", "TXT"))
    dns.sort()
    ev.write("th-04", "evidence/dns.csv", "time,host,query,qtype\n" + "".join(f"{soc.hms(soc.DAY + 7 * 3600 + t)},{h},{q},{y}\n" for t, h, q, y in dns))
    procs = [{"time": soc.hms(soc.DAY + 7 * 3600 + 480), "host": "ws-19", "user": "chloe", "process": "sh", "cmdline": "echo '*/3 * * * * /home/chloe/.local/bin/sysupd' > /tmp/c; crontab /tmp/c"},
             {"time": soc.hms(soc.DAY + 7 * 3600 + 590), "host": "ws-19", "user": "chloe", "process": "sysupd", "cmdline": "/home/chloe/.local/bin/sysupd"}]
    for _ in range(40):
        procs.append({"time": soc.hms(soc.DAY + 7 * 3600 + r.randint(0, 30000)), "host": f"ws-{r.randint(1, 25):02d}", "user": r.choice(["amina", "bilal", "chloe"]),
                      "process": r.choice(["firefox", "code", "git", "ls"]), "cmdline": "(normal activity)"})
    procs.sort(key=lambda e: e["time"])
    ev.write("th-04", "evidence/process_events.jsonl", soc.jl(procs))
    ev.write("th-04", "intel.txt", "Partner intelligence note (fictional): a group active in your sector keeps access with per-user scheduled\n"
                                   "jobs and moves small amounts of data out through DNS, in TXT queries with long encoded labels.\n")
    ev.write("th-04", "hunt_report.md", template("Hunt report", [("Hypothesis", "what you looked for and why"), ("Data and method", "sources, queries, measures"),
                                                                  ("Findings", "hosts, accounts, domains, times, with the evidence"), ("Benign explanations ruled out", "what looked odd but is normal, and why"),
                                                                  ("Detection", "the rule you wrote and its limits"), ("Recommendations", "response and what to hunt next")]))
    ev.write("th-04", "form_check.py", FORM_CHECK)
    def dns_events(prefix, seed, n_attack):
        rr = random.Random(seed)
        out, n = [], 0
        def add(q, qtype, attack):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + rr.randint(0, 86000), "host": f"ws-{rr.randint(1, 40):02d}", "query": q, "qtype": qtype, "_attack": attack})
        for _ in range(n_attack):
            add(rand_label(rr, rr.randint(32, 52)) + "." + rr.choice(["t.metrics-sync", "x.cdn-check", "q.status-api"]) + ".example.invalid", "TXT", True)
        for _ in range(30):
            add(rr.choice(["_dmarc.partner.example.invalid", "selector1._domainkey.mail.example.invalid", "example.invalid"]), "TXT", False)
        for _ in range(60):
            add(rr.choice(["mail.corp.example.invalid", "docs.example.invalid"]), "A", False)
        for _ in range(10):  # long but readable labels on A records: CDN names
            add("assets-production-eu-west-static-content-01.cdn.example.invalid", "A", False)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("th-04", dns_events("th4-d", 61, 12), dns_events("th4-t", 62, 15), "where qtype == TXT\nwhere query matches ^[a-z0-9]{30,}\\.\n")
    ev.write("th-04", "rule.txt", "title (your rule)\n")
    ev.write("th-04", "README.txt", "A partner shared an intelligence note (intel.txt). Decide what to look for, hunt through evidence/ (DNS and\n"
                                    "process events, synthetic), then deliver: the checkpoints in the app; hunt_report.md (python3 form_check.py\n"
                                    "hunt_report.md Hypothesis 'Data and method' Findings 'Benign explanations ruled out' Detection Recommendations);\n"
                                    "rule.txt scored by python3 mdetect.py check rule.txt. Its completion code is the flag.\n")
    ev.lab(id="th-04", title=T("Hunt week", "Semaine de chasse"), mode="unguided", level=7, skills=["logs", "detection", "networking"], tools=["python3"], minutes=50,
           domain="threat-hunting", env="synthetic", mixed=True, simulation=True, concepts=["intel_driven_hunting", "dns_tunnelling", "scheduled_persistence", "hunt_report", "detection_rule"],
           objective=T("Turn an intelligence note into hypotheses, hunt across DNS and process events, report, and hand over a detection.",
                       "Transforme une note de renseignement en hypothèses, chasse dans les événements DNS et processus, rends compte et livre une détection."),
           steps={}, hints=T(["Write the note's two behaviours as hypotheses you could test in the data you have.",
                              "One source shows which machine sends unusual queries; the other shows how something keeps running there.",
                              "TXT is also used legitimately (mail security records): your rule needs more than the query type."],
                             ["Écris les deux comportements de la note comme des hypothèses testables avec tes données.",
                              "Une source montre quelle machine envoie des requêtes inhabituelles ; l'autre comment quelque chose continue d'y tourner.",
                              "TXT sert aussi légitimement (enregistrements de sécurité mail) : ta règle doit regarder plus que le type."]),
           solution=T("Hypothesis 1 (DNS exfiltration): ws-19 sends 180 TXT queries with 40-character random labels under t.metrics-sync.example.invalid, every 160 s; the only other TXT queries are short DMARC lookups from the mail gateway. Hypothesis 2 (scheduled persistence): on ws-19, chloe's session wrote a crontab running /home/chloe/.local/bin/sysupd every three minutes, and sysupd started minutes before the queries began. Report both with evidence; rule out the DMARC lookups; detection: where qtype == TXT + where query matches ^[a-z0-9]{30,}\\. (long encoded first label), which ignores readable long CDN names on A records. Recommendations: isolate ws-19, remove the crontab and binary, block the domain, hunt for the same pattern under other parent domains.",
                      "Hypothèse 1 (exfiltration DNS) : ws-19 envoie 180 requêtes TXT avec des étiquettes aléatoires de 40 caractères sous t.metrics-sync.example.invalid, toutes les 160 s ; les seules autres requêtes TXT sont de courtes recherches DMARC de la passerelle mail. Hypothèse 2 (persistance planifiée) : sur ws-19, la session de chloe a écrit une crontab lançant /home/chloe/.local/bin/sysupd toutes les trois minutes, et sysupd a démarré juste avant les requêtes. Détection : where qtype == TXT + where query matches ^[a-z0-9]{30,}\\. ; elle ignore les longs noms lisibles de CDN en A. Recommandations : isoler ws-19, retirer la crontab et le binaire, bloquer le domaine, chasser le même motif ailleurs."),
           flag=flag,
           stages=[mx.stage("host", "Which machine matches the note? (host name)", "Quelle machine correspond à la note ? (nom)", ["ws-19"]),
                   mx.stage("domain", "Where do its queries go? (the domain under which the labels change)", "Où vont ses requêtes ? (le domaine sous lequel les étiquettes changent)",
                            ["t.metrics-sync.example.invalid", "metrics-sync.example.invalid"]),
                   mx.stage("keep", "What keeps it running? (full path of the program)", "Qu'est-ce qui le fait tourner ? (chemin complet du programme)", ["/home/chloe/.local/bin/sysupd"])])


def main():
    for d in IDS:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    delegation(); dc_events(); attack_paths(); ad_simulation(); first_hypothesis(); stacking(); low_and_slow(); hunt_simulation()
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
    print(f"{len(ev.NEW)} specialization labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
