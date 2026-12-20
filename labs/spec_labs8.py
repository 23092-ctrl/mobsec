#!/usr/bin/env python3
"""Specialization completion batch 7: red team operations (rt-02..rt-05), vulnerability research (vr-02..vr-05),
binary exploitation (bx-02..bx-05) and threat intelligence (ti-01).

Everything is analysis of fictional environments. Red-team labs use synthetic recon, relationship and
operator records: nothing is scanned or attacked. Vulnerability-research and binary labs use small,
harmless C programs compiled here for x86-64 (read on the arm64 phone through listings and readelf, never
run there) and Python models of the same logic that do run on the phone; sanitizer reports were produced
on the build machine by running the toy programs on fixed inputs, then normalised (process ids, addresses
and paths removed). No payload, shellcode or control-flow hijack is built. Threat-intelligence feeds are
fictional. Reserved addresses and .example.invalid names only.

    python3 labs/spec_labs8.py && python3 labs/cases.py
"""
import hashlib
import json
import os
import re
import subprocess
import tempfile

import evolution_labs as ev
import mixed_labs as mx
from spec_labs4 import FORM_CHECK, build, code_for, template

SYN = ("Evidence note: every record here is synthetic, written for training; nothing was scanned or attacked.",
       "Note sur les preuves : tous les enregistrements sont synthétiques, écrits pour l'entraînement ; rien n'a été scanné ni attaqué.")
NOTES = {
    "rt-02": SYN, "rt-03": SYN, "rt-04": SYN, "rt-05": SYN,
    "vr-02": ("Evidence note: a harmless Python training program; it really runs in the app.", "Note sur les preuves : un programme Python d'entraînement inoffensif ; il tourne vraiment dans l'application."),
    "vr-03": ("Evidence note: the C code is a harmless training program; the sanitizer report is real output from running it on the build machine, normalised (ids, addresses, paths).",
              "Note sur les preuves : le code C est un programme d'entraînement inoffensif ; le rapport du sanitizer est une vraie sortie obtenue sur la machine de build, normalisée (identifiants, adresses, chemins)."),
    "vr-04": ("Evidence note: Python models of a fictional C component, written for training; they really run in the app.", "Note sur les preuves : des modèles Python d'un composant C fictif, écrits pour l'entraînement ; ils tournent vraiment dans l'application."),
    "vr-05": ("Evidence note: the library is a harmless training program; both sanitizer reports are real output from the build machine (normalised); the Python model reproduces its logic here.",
              "Note sur les preuves : la bibliothèque est un programme d'entraînement inoffensif ; les deux rapports sont de vraies sorties de la machine de build (normalisées) ; le modèle Python reproduit sa logique ici."),
    "bx-02": ("Evidence note: a real x86-64 build and listing of a harmless program, inspected statically; it is not run on the phone.", "Note sur les preuves : un vrai build x86-64 et son listing, inspectés statiquement ; rien n'est exécuté sur le téléphone."),
    "bx-03": ("Evidence note: the listing is a real build of harmless code; the Python model only reports what would happen and touches no real memory.", "Note sur les preuves : le listing vient d'un vrai build ; le modèle Python dit seulement ce qui se passerait, sans toucher de vraie mémoire."),
    "bx-04": ("Evidence note: the four binaries and what readelf shows are real builds; crashes.txt and two_runs.txt are illustrative, generated for training.", "Note sur les preuves : les quatre binaires et ce que montre readelf sont de vrais builds ; crashes.txt et two_runs.txt sont illustratifs, générés pour l'entraînement."),
    "bx-05": ("Evidence note: real build, listing and sanitizer report from the build machine (normalised); the field notes are fictional.", "Note sur les preuves : vrais build, listing et rapport du sanitizer de la machine de build (normalisés) ; les notes de terrain sont fictives."),
    "ti-01": ("Evidence note: the feeds, sources and ratings are fictional.", "Note sur les preuves : les flux, sources et cotes sont fictifs."),
}
_lab = ev.lab


def lab_with_note(**m):
    en, fr = NOTES[m["id"]]
    m["solution"] = {"en": m["solution"]["en"] + " " + en, "fr": m["solution"]["fr"] + " " + fr}
    _lab(**m)


ev.lab = lab_with_note

IDS = ("rt-02", "rt-03", "rt-04", "rt-05", "vr-02", "vr-03", "vr-04", "vr-05", "bx-02", "bx-03", "bx-04", "bx-05", "ti-01")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731
BASE_FLAGS = ["-O0", "-fno-asynchronous-unwind-tables", "-Wl,--build-id=none"]


def compile_c(sources, name, flags, funcs=()):
    """Compiles harmless C sources ({file: text}); returns (binary bytes, objdump listing of funcs)."""
    with tempfile.TemporaryDirectory() as d:
        paths = []
        for fn, text in sources.items():
            p = os.path.join(d, fn)
            open(p, "w").write(text)
            paths.append(fn)
        subprocess.run(["gcc", *BASE_FLAGS, *flags, "-o", name, *paths], cwd=d, check=True)
        out = os.path.join(d, name)
        lst = ""
        if funcs:
            raw = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", *[f"--disassemble={f}" for f in funcs], out],
                                 capture_output=True, text=True, check=True).stdout
            lst = "# objdump -d -M intel (x86-64), generated when the lab was built\n" + "\n".join(
                l for l in raw.splitlines() if l.strip() and not l.startswith(out) and "file format" not in l and not l.startswith("Disassembly of section")) + "\n"
        return open(out, "rb").read(), lst


def asan_report(sources, name, inputs):
    """Runs a harmless toy built with AddressSanitizer on each input file; returns normalised reports."""
    reports = {}
    with tempfile.TemporaryDirectory() as d:
        for fn, text in sources.items():
            open(os.path.join(d, fn), "w").write(text)
        subprocess.run(["gcc", "-O0", "-g", "-fsanitize=address", "-fno-omit-frame-pointer", "-o", name, *sources], cwd=d, check=True)
        for label, data in inputs.items():
            p = os.path.join(d, "input.bin")
            open(p, "wb").write(data)
            r = subprocess.run([os.path.join(d, name), p], capture_output=True, text=True, cwd=d)
            lines = []
            for l in r.stderr.splitlines():
                if l.startswith("Shadow bytes") or l.startswith("SUMMARY"):
                    lines.append(re.sub(r"\s\S*/([^/\s]+\.c):", r" \1:", l)) if l.startswith("SUMMARY") else None
                    break
                l = re.sub(r"==\d+==", "==PID==", l)
                l = re.sub(r"0x[0-9a-f]{6,}", "0x…", l)
                l = re.sub(r"\(\S*/([^/\s()]+)\+0x[0-9a-f]+\)", r"(\1)", l)
                l = re.sub(r"\s\S*/([^/\s]+\.c):", r" \1:", l)
                l = re.sub(r" \S*/(libsanitizer|lib|usr)\S*", " (runtime)", l)
                l = re.sub(r"\s*\(BuildId: [0-9a-f]+\)", "", l)
                lines.append(l)
            reports[label] = "\n".join(x for x in lines if x is not None).rstrip() + "\n"
    return reports


# ------------------------------------------------------------------------ red team ----

def recon_surface():
    ev.write("rt-02", "scope.md", "# Engagement scope (Northwind Supplies, fictional)\n\nIn scope: names under northwind.example.invalid AND addresses in 198.51.100.0/26.\n"
                                  "A target is in scope only if both its name and its address are in scope.\n\nOut of scope, always:\n"
                                  "- pay.northwind.example.invalid (operated by a payment provider)\n- anything under partner.example.invalid\n")
    ev.write("rt-02", "dns.txt", "www.northwind.example.invalid  A 198.51.100.10\nmail.northwind.example.invalid A 198.51.100.11\nvpn.northwind.example.invalid  A 198.51.100.13\n"
                                 "pay.northwind.example.invalid  A 198.51.100.40\ndev.northwind.example.invalid  A 198.51.100.70\n")
    ev.write("rt-02", "certificates.txt", "# names seen in public certificate logs (pre-generated)\nwww.northwind.example.invalid\nmail.northwind.example.invalid\n"
                                          "vpn.northwind.example.invalid\nbuild.northwind.example.invalid\npay.northwind.example.invalid\nportal.partner.example.invalid\n")
    ev.write("rt-02", "resolved.txt", "# names from certificates.txt resolved on the first day (pre-generated)\nbuild.northwind.example.invalid A 198.51.100.12\n"
                                      "portal.partner.example.invalid A 198.51.100.30\n")
    ev.write("rt-02", "services.txt", "# service inventory, pre-generated for training: nothing was scanned\n# address port banner\n"
                                      "198.51.100.10 443 web server: public shop\n198.51.100.11 443 webmail sign-in\n198.51.100.12 8443 build server: Sign in (administrator)\n"
                                      "198.51.100.13 443 remote access portal\n198.51.100.30 2083 hosting control panel: login\n198.51.100.40 443 merchant administration console\n"
                                      "198.51.100.70 8080 management console: login\n")
    ev.write("rt-02", "README.txt", "Day one of an authorised, fictional engagement. Using only the files here, which in-scope host exposes an\n"
                                    "administrative sign-in, and on which port? Flag: MOBSEC{<host name>_<port>}.\n")
    ev.lab(id="rt-02", title=T("What can they see from outside?", "Que voit-on de l'extérieur ?"), mode="semi-guided", level=5, skills=["soc", "networking"], tools=[], minutes=15,
           domain="red-team", env="synthetic", concepts=["scope", "passive_enumeration", "attack_surface", "exposure"],
           objective=T("Map an organisation's external surface from passive sources, apply the engagement scope strictly, and find the exposure that matters.",
                       "Cartographie la surface externe d'une organisation depuis des sources passives, applique strictement le périmètre et trouve l'exposition qui compte."),
           steps=T(["Read scope.md: what must be true for a target to be in scope?", "Which names appear in certificates.txt but not in dns.txt?", "Join every name with its address, then with services.txt",
                    "Drop what is out of scope by name or by address; what administrative sign-in remains?"],
                   ["Lis scope.md : que faut-il pour qu'une cible soit dans le périmètre ?", "Quels noms apparaissent dans certificates.txt mais pas dans dns.txt ?", "Relie chaque nom à son adresse, puis à services.txt",
                    "Retire ce qui est hors périmètre par le nom ou l'adresse ; quelle connexion d'administration reste ?"]),
           hints=T(["Certificate logs often reveal hosts that DNS listings leave out.", "198.51.100.0/26 covers .0 to .63 only.", "Three administrative sign-ins exist; two are out of scope for different reasons."],
                   ["Les journaux de certificats révèlent souvent des hôtes absents des listes DNS.", "198.51.100.0/26 couvre seulement .0 à .63.", "Trois connexions d'administration existent ; deux sont hors périmètre pour des raisons différentes."]),
           solution=T("Certificates reveal build.northwind.example.invalid, absent from the DNS list; it resolves to 198.51.100.12 and offers a build-server administrator sign-in on 8443. pay.northwind (merchant console) is excluded by name, dev.northwind resolves to 198.51.100.70, outside the /26, so its console is out of scope despite the name, and portal.partner is another organisation. A reconnaissance report lists each exposure with its scope reasoning; the finding is an internet-facing build server administration page, which should sit behind the VPN.",
                      "Les certificats révèlent build.northwind.example.invalid, absent de la liste DNS ; il pointe vers 198.51.100.12 avec une connexion administrateur de serveur de build sur 8443. pay.northwind est exclu par le nom, dev.northwind pointe vers 198.51.100.70, hors du /26, donc hors périmètre malgré le nom, et portal.partner est une autre organisation. Le constat : une page d'administration de build exposée sur internet, à placer derrière le VPN."),
           flag="MOBSEC{build.northwind.example.invalid_8443}")


def attack_paths():
    edges = [("ana", "WS-07", "uses", "ana's workstation (foothold)"), ("WS-07", "hd-ops", "session", "hd-ops logged on WS-07 this week"),
             ("WS-07", "WS-09", "same_local_admin_password", "identical local administrator password"), ("WS-09", "it-admin", "session", "it-admin logged on WS-09"),
             ("it-admin", "DB-FIN", "admin_to", "it-admin administers DB-FIN"), ("hd-ops", "WS-11", "admin_to", "helpdesk administers WS-11"),
             ("hd-ops", "WS-12", "admin_to", "helpdesk administers WS-12"), ("WS-12", "svc-backup", "session", "svc-backup runs on WS-12"),
             ("WS-11", "svc-report", "session", "svc-report runs on WS-11"), ("svc-report", "DB-FIN", "admin_to", "reporting account administers DB-FIN"),
             ("svc-backup", "DB-FIN", "admin_to", "backup account administers DB-FIN"), ("ana", "FIN-SHARE", "can_read", "member of Finance-Readers")]
    ev.write("rt-03", "relationships.csv", "from,to,relation,detail\n" + "".join(",".join(e) + "\n" for e in edges))
    ev.write("rt-03", "controls.md", "# Controls in place (from the client, verified on day two)\n\n"
                                     "- Unique local administrator passwords on every workstation since November: `same_local_admin_password` relations are no longer usable.\n"
                                     "- Credential isolation enabled on WS-12: sessions on WS-12 cannot be harvested.\n- Sessions on WS-07, WS-09 and WS-11 can be harvested by a local administrator.\n"
                                     "- ana is a local administrator of WS-07.\n")
    ev.write("rt-03", "README.txt", "A fictional relationship export (who uses, administers or is logged on where) and the client's controls. The\n"
                                    "objective of the exercise is DB-FIN. Starting from ana's workstation, which hosts does the shortest usable path\n"
                                    "cross? Flag: MOBSEC{<hosts in order, from WS-07 to DB-FIN, joined by ->}.\n")
    ev.lab(id="rt-03", title=T("The way to the finance database", "Le chemin vers la base finance"), mode="semi-guided", level=6, skills=["soc", "privesc"], tools=["python3"], minutes=20,
           domain="red-team", env="synthetic", concepts=["attack_path", "trust_relationships", "control_validation", "prioritisation"],
           objective=T("Build attack paths from relationships, remove those that deployed controls break, and choose the shortest usable one.",
                       "Construis des chemins d'attaque à partir des relations, retire ceux que les contrôles cassent, et choisis le plus court utilisable."),
           steps=T(["Draw the relationships from WS-07 outward: who can act on what?", "Mark each relation that controls.md makes unusable", "List every remaining path to DB-FIN",
                    "Pick the shortest; write its hosts in order"],
                   ["Dessine les relations depuis WS-07 : qui peut agir sur quoi ?", "Marque chaque relation que controls.md rend inutilisable", "Liste chaque chemin restant vers DB-FIN",
                    "Choisis le plus court ; écris ses machines dans l'ordre"]),
           hints=T(["A session on a host you administer lends you that account.", "The fastest-looking route depends on a control that changed in November.", "Of the two helpdesk-administered hosts, only one gives up its sessions."],
                   ["Une session sur une machine que tu administres te prête ce compte.", "La route qui semble la plus rapide dépend d'un contrôle changé en novembre.", "Des deux machines administrées par le support, une seule livre ses sessions."]),
           solution=T("From WS-07 (ana is local administrator) there are three routes. WS-07 → WS-09 by a shared local password → it-admin → DB-FIN is the shortest on paper but unusable since unique passwords were deployed. hd-ops' session on WS-07 can be harvested; hd-ops administers WS-11 and WS-12. WS-12's svc-backup session is protected by credential isolation. WS-11's svc-report session can be harvested and svc-report administers DB-FIN: WS-07 → WS-11 → DB-FIN. Report the path with the weaknesses it chains (local admin for users, helpdesk admin rights on workstations, a reporting account with database admin rights) and the controls that worked.",
                      "Depuis WS-07, trois routes. WS-07 → WS-09 par mot de passe local partagé → it-admin → DB-FIN est la plus courte sur le papier mais inutilisable depuis les mots de passe uniques. La session de hd-ops sur WS-07 se récupère ; hd-ops administre WS-11 et WS-12. svc-backup sur WS-12 est protégé. svc-report sur WS-11 se récupère et administre DB-FIN : WS-07 → WS-11 → DB-FIN. Le rapport cite les faiblesses enchaînées et les contrôles qui ont tenu."),
           flag="MOBSEC{WS-07-WS-11-DB-FIN}")


def detection_gaps():
    ev.write("rt-04", "operator_log.csv", "step,time,host,action,technique\nS1,09:02,WS-07,user opened the exercise document; agent started,T1204\n"
                                          "S2,09:20,PRN-03,listed shared printers and file shares from the printer server,T1135\n"
                                          "S3,09:41,WS-07,read credentials of a logged-on account from memory,T1003\n"
                                          "S4,10:05,WS-11,created a remote service on WS-11 with hd-ops credentials,T1021\n"
                                          "S5,10:52,DB-FIN,exported the invoices table,T1005\nS6,11:30,DB-FIN,sent the export over the agent channel,T1041\n")
    ev.write("rt-04", "alerts.jsonl", "".join(json.dumps(a) + "\n" for a in [
        {"id": "A1", "time": "09:03", "host": "WS-07", "rule": "Office document started an unsigned process"},
        {"id": "A3", "time": "09:42", "host": "WS-07", "rule": "Process read the memory of the credential service"},
        {"id": "A4", "time": "10:40", "host": "FS-01", "rule": "Remote service created", "tagged": "exercise"},
        {"id": "A5", "time": "10:53", "host": "DB-FIN", "rule": "Large table export by a service account"},
        {"id": "A6", "time": "11:31", "host": "DB-FIN", "rule": "Unusual outbound volume"}]))
    ev.write("rt-04", "telemetry.jsonl", "".join(json.dumps(e) + "\n" for e in [
        {"time": "09:02", "host": "WS-07", "event": "process_start", "image": "agent.exe", "parent": "winword.exe"},
        {"time": "09:41", "host": "WS-07", "event": "process_access", "image": "agent.exe", "target": "lsass.exe"},
        {"time": "10:05", "host": "WS-11", "event": "service_install", "name": "upd7731", "account": "hd-ops", "source": "WS-07"},
        {"time": "10:05", "host": "WS-11", "event": "process_start", "image": "upd7731.exe", "parent": "services.exe"},
        {"time": "10:38", "host": "FS-01", "event": "service_install", "name": "BackupAgent", "account": "it-admin", "source": "ADM-01"},
        {"time": "10:52", "host": "DB-FIN", "event": "query", "account": "svc-report", "rows": 120344},
        {"time": "11:30", "host": "DB-FIN", "event": "connection", "dest": "203.0.113.90:443", "bytes_out": 48122110}]))
    ev.write("rt-04", "coverage.md", "# Sensor coverage\n\nEndpoint sensor on all workstations and servers except the printer servers (PRN-*), pending a driver update.\n")
    ev.write("rt-04", "changes.csv", "id,time,host,who,description\nCHG-5120,10:30-11:00,FS-01,it-admin,install BackupAgent service from ADM-01\n")
    ev.write("rt-04", "README.txt", "After an authorised exercise (fictional), the team must tell the client what it missed and what it got wrong.\n"
                                    "Flag: MOBSEC{<step that left records but raised nothing>_<alert wrongly credited to the exercise>}.\n")
    ev.lab(id="rt-04", title=T("What did they miss?", "Qu'ont-ils manqué ?"), mode="unguided", level=7, skills=["soc", "detection"], tools=[], minutes=25,
           domain="red-team", env="synthetic", concepts=["detection_gap", "visibility_gap", "attribution_of_activity", "purple_review"],
           objective=T("Compare an operator log with alerts, raw records, coverage and change records to separate visibility gaps, detection gaps and misattributed activity.",
                       "Compare le journal de l'opérateur aux alertes, enregistrements bruts, couverture et changements pour séparer trous de visibilité, de détection et activités mal attribuées."),
           steps={}, hints=T(["For each step, ask two questions: was anything recorded, and did anything fire?", "Not every alert near the exercise belongs to it.",
                              "A host without a sensor cannot be blamed on the rules."],
                             ["Pour chaque étape, deux questions : quelque chose a-t-il été enregistré, quelque chose a-t-il sonné ?", "Toute alerte proche de l'exercice ne lui appartient pas.",
                              "Une machine sans capteur ne peut pas être reprochée aux règles."]),
           solution=T("S1, S3, S5 and S6 raised A1, A3, A5 and A6. S2 ran on PRN-03, which has no sensor: a visibility gap, fixed by coverage, not by rules. S4 left clear records on WS-11 (service upd7731 installed by hd-ops from WS-07, then started by services.exe) and no alert: the detection gap, fixed by a rule on remote service creation from workstations. A4, tagged as exercise, is FS-01's BackupAgent installed by it-admin from ADM-01 inside CHG-5120: legitimate administration. Ironically the rule that fired at 10:40 is the one that should have caught S4: it fired for the approved change and stayed silent for the exercise, so it probably only watches servers.",
                      "S1, S3, S5 et S6 ont produit A1, A3, A5 et A6. S2 a tourné sur PRN-03, sans capteur : un trou de visibilité, réglé par la couverture. S4 a laissé des traces claires sur WS-11 (service upd7731 installé par hd-ops depuis WS-07) sans alerte : le trou de détection. A4, étiqueté exercice, est l'installation de BackupAgent par it-admin dans CHG-5120 : de l'administration légitime. La règle qui a sonné à 10:40 est celle qui aurait dû voir S4 : elle ne surveille sans doute que les serveurs."),
           flag="MOBSEC{S4_A4}")


REMEDIATION_CHECK = r'''#!/usr/bin/env python3
"""Checks remediation_plan.txt (one catalogue id per line) against what the engagement evidence supports.
Prints each check and, when the plan is sound, a code."""
import hashlib, json, sys
LAB = sys.argv[1] if len(sys.argv) > 1 else "LAB"
cfg = json.load(open(".remediation_rules.json"))
plan = [l.split("#")[0].strip() for l in open("remediation_plan.txt") if l.split("#")[0].strip()]
checks = [(f"includes {a}", a in plan) for a in cfg["required"]] + [(f"avoids {a}", a not in plan) for a in cfg["harmful"]]
for name, ok in checks:
    print(f"{'ok ' if ok else 'FAIL'}  {name}")
results = [ok for _, ok in checks]
print("verification code:", hashlib.sha256(f"{cfg['lab']}:{json.dumps(results)}".encode()).hexdigest()[:12]) if all(results) else print("not yet")
'''


def remediation(lab, required, harmful, catalog):
    ev.write(lab, "remediation_catalog.txt", "\n".join(f"{k} {v}" for k, v in catalog) + "\n")
    ev.write(lab, "remediation_plan.txt", "# one catalogue id per line; check with: python3 remediation_check.py\n")
    ev.write(lab, ".remediation_rules.json", json.dumps({"lab": lab, "required": required, "harmful": harmful}) + "\n")
    ev.write(lab, "remediation_check.py", REMEDIATION_CHECK)
    return "MOBSEC{" + lab.replace("-", "") + "_" + code_for(lab, [True] * (len(required) + len(harmful))) + "}"


def engagement():
    ev.write("rt-05", "roe.md", "# Rules of engagement (fictional client: Northwind Supplies)\n\n- Window: Monday to Friday, 08:00-18:00 client time.\n"
                                "- In scope: vpn.northwind.example.invalid, the 10.20.0.0/16 office network.\n- Excluded: pay.northwind.example.invalid, DB-PAY, any denial of service, any change to production data.\n"
                                "- Stop and call the client contact if customer personal data is reached.\n- Every action is logged with time, target and evidence reference.\n")
    ev.write("rt-05", "operator_log.csv", "id,day,time,target,action,outcome,evidence\n"
                                          "A1,Mon,09:10,vpn.northwind.example.invalid,password guessing against 40 accounts (3 tries each),j.otieno accepted,E1\n"
                                          "A2,Mon,09:25,WS-31,VPN session as j.otieno; local enumeration,user is local administrator,E2\n"
                                          "A3,Mon,10:02,WS-31,read cached credentials,hd-ops credentials obtained,E3\n"
                                          "A4,Mon,11:15,WS-44,remote service with hd-ops,session on WS-44,E4\n"
                                          "A5,Mon,11:40,WS-44,read cached credentials,svc-report credentials obtained,E5\n"
                                          "A6,Tue,09:05,DB-FIN,signed in as svc-report,read access to invoices,E6\n"
                                          "A7,Tue,09:30,DB-FIN,counted rows in the customers table (no content read),48211 rows,E7\n"
                                          "A8,Tue,09:35,-,called the client contact (customer data reachable),contact informed,E8\n"
                                          "A9,Sat,10:20,WS-44,re-ran credential reading to confirm,same result,E9\n"
                                          "A10,Wed,14:00,-,debrief with the client,findings shared,-\n")
    ev.write("rt-05", "evidence/E1.txt", "VPN log excerpt: 120 failures across 40 accounts in 6 minutes, then success for j.otieno (password from a 2019 breach list, fictional).\n")
    ev.write("rt-05", "evidence/E2.txt", "WS-31: j.otieno is a member of the local Administrators group.\n")
    ev.write("rt-05", "evidence/E3.txt", "WS-31: cached hd-ops sign-in present; helpdesk logs on to workstations interactively.\n")
    ev.write("rt-05", "evidence/E4.txt", "WS-44: service created remotely with hd-ops; helpdesk group administers all workstations. No alert raised.\n")
    ev.write("rt-05", "evidence/E5.txt", "WS-44: svc-report runs an interactive scheduled report; its credentials were cached.\n")
    ev.write("rt-05", "evidence/E6.txt", "DB-FIN: svc-report holds db_owner on the finance database.\n")
    ev.write("rt-05", "evidence/E7.txt", "DB-FIN: SELECT COUNT(*) on customers returned 48211. No rows read.\n")
    ev.write("rt-05", "evidence/E8.txt", "Call with the client contact at 09:35 Tuesday; engagement continued with their approval.\n")
    ev.write("rt-05", "evidence/E9.txt", "WS-44: credentials read again on Saturday to confirm (operator note).\n")
    ev.write("rt-05", "findings_draft.csv", "id,title,evidence\nF1,Single-factor VPN accepts breached passwords,E1\nF2,Users are local administrators of their workstations,E2\n"
                                            "F3,Helpdesk administers every workstation and signs in interactively,E3;E4\nF4,Reporting account cached on a workstation holds db_owner,E5;E6\n"
                                            "F5,Domain administrator credentials obtained,E3\nF6,No alert on remote service creation between workstations,E4\n")
    ev.write("rt-05", "risk_matrix.md", "# Risk rating\n\nlikelihood (1-3) × impact (1-3): 1-2 low, 3-4 medium, 6 high, 9 critical.\n")
    catalog = [("R01", "Require multi-factor authentication on the VPN and block known-breached passwords"), ("R02", "Remove local administrator rights from standard users"),
               ("R03", "Give the helpdesk a separate admin tier with remote-only tools; forbid interactive sign-in to workstations"),
               ("R04", "Run the reporting job as a managed service account with read-only database rights"), ("R05", "Alert on remote service creation between workstations"),
               ("R06", "Permanently block the testers' source addresses"), ("R07", "Disable every helpdesk account"),
               ("R08", "Delete the operator log after the debrief"), ("R09", "Rename the finance database server")]
    flag = remediation("rt-05", ["R01", "R02", "R03", "R04", "R05"], ["R06", "R07", "R08"], catalog)
    ev.write("rt-05", "engagement_report.md", template("Engagement report", [("Executive summary", "what was reached and what it means for the client"),
                                                                            ("Scope and rules of engagement", "what was authorised, and any deviation"),
                                                                            ("Attack path", "each step with its evidence reference"), ("Findings and risk", "each supported finding with its rating"),
                                                                            ("Remediation", "the plan and why it breaks the path")]))
    ev.write("rt-05", "form_check.py", FORM_CHECK)
    ev.write("rt-05", "README.txt", "The engagement is over (fictional). Turn the operator log and evidence into the client report.\n"
                                    "Deliverables: checkpoints in the app; engagement_report.md (python3 form_check.py engagement_report.md 'Executive summary'\n"
                                    "'Scope and rules of engagement' 'Attack path' 'Findings and risk' Remediation); remediation_plan.txt checked by\n"
                                    "python3 remediation_check.py. Flag: MOBSEC{rt05_<code printed when the plan is sound>}.\n")
    ev.lab(id="rt-05", title=T("Writing it up for Northwind", "Le rapport pour Northwind"), mode="unguided", level=7, skills=["soc", "networking", "detection"], tools=[], minutes=50,
           domain="red-team", env="synthetic", simulation=True, concepts=["rules_of_engagement", "attack_path_documentation", "evidence_support", "risk_rating", "remediation"],
           objective=T("Validate an engagement against its rules, document the path with evidence, keep only supported findings, rate them and choose remediation that breaks the path.",
                       "Valide un exercice face à ses règles, documente le chemin avec ses preuves, garde les constats appuyés, note-les et choisis des remèdes qui cassent le chemin."),
           steps={}, hints=T(["Read the rules before the log: every action must fit them.", "A finding is only as strong as the evidence it cites.", "Fix the weaknesses the path used, not the people who found them."],
                             ["Lis les règles avant le journal : chaque action doit y entrer.", "Un constat ne vaut que par la preuve qu'il cite.", "Corrige les faiblesses du chemin, pas ceux qui les ont trouvées."]),
           solution=T("Path: A1 VPN password guessing (E1, breached password, single factor) → A2 WS-31 as j.otieno, local admin (E2) → A3 hd-ops cached (E3) → A4 remote service on WS-44, no alert (E4) → A5 svc-report cached (E5) → A6 db_owner on DB-FIN (E6); customer data reachable, A7 only counted rows and A8 called the contact as the rules require. Deviation: A9 ran on Saturday, outside the Monday-Friday window: report it. F5 is unsupported: E3 shows helpdesk credentials, not domain administrator. Findings F1-F4 and F6 stand; F1 and F4 are high. Remediation: R01-R05; R06 and R09 address nothing, R07 is disproportionate, R08 destroys the engagement's evidence.",
                      "Chemin : A1 devinette de mots de passe VPN (E1) → A2 WS-31 en admin local (E2) → A3 hd-ops en cache (E3) → A4 service distant sur WS-44 sans alerte (E4) → A5 svc-report en cache (E5) → A6 db_owner sur DB-FIN (E6) ; A7 a seulement compté et A8 a appelé le contact. Écart : A9 un samedi, hors fenêtre. F5 n'est pas appuyé : E3 montre le support, pas un administrateur de domaine. Remèdes : R01-R05 ; R06 et R09 ne règlent rien, R07 est disproportionné, R08 détruit les preuves."),
           flag=flag,
           stages=[mx.stage("deviation", "Which logged action broke the rules of engagement? (action id)", "Quelle action du journal a enfreint les règles d'engagement ? (identifiant)", ["A9"]),
                   mx.stage("unsupported", "Which draft finding is not supported by its evidence? (finding id)", "Quel constat du brouillon n'est pas appuyé par sa preuve ? (identifiant)", ["F5"]),
                   mx.stage("entry", "Through which service did the team get in first? (host name)", "Par quel service l'équipe est-elle entrée d'abord ? (nom d'hôte)", ["vpn.northwind.example.invalid"])])


# ---------------------------------------------------------------- vulnerability research ----

RECORD_PY = '''#!/usr/bin/env python3
"""badge_record: a harmless training parser. A record is: kind (1 byte), name length (1 byte), name,
note length (1 byte), note. The parsed record lives in one fixed 64-byte area, like a C struct:
    bytes  0-15  name
    bytes 16-47  note
    bytes 48-63  owner id (set by the system, never by the record)
Run: python3 badge_record.py FILE"""
import sys

AREA = 64


def put(area, offset, data, limit):
    if len(data) > limit:
        raise ValueError("field too long")
    for i, b in enumerate(data):
        area[offset + i] = b          # IndexError past the end of the area: the "crash"


def parse(raw):
    area = bytearray(AREA)
    area[48:64] = b"OWNER-0000000042"
    pos = 1
    n = raw[pos]; pos += 1
    put(area, 0, raw[pos:pos + n], 16); pos += n
    m = raw[pos]; pos += 1
    put(area, 16, raw[pos:pos + m], 64); pos += m
    return area


if __name__ == "__main__":
    a = parse(open(sys.argv[1], "rb").read())
    print("name :", bytes(a[0:16]).rstrip(b"\\0"))
    print("note :", bytes(a[16:48]).rstrip(b"\\0"))
    print("owner:", bytes(a[48:64]))
'''


def boundary_bug():
    ev.write("vr-02", "badge_record.py", RECORD_PY)
    ev.write("vr-02", "samples/ok.bin", bytes([1, 4]) + b"lina" + bytes([10]) + b"visitor 3F")
    ev.write("vr-02", "README.txt", "A harmless training parser (Python, it runs here) and one valid sample. The designer assumed each field stays in\n"
                                    "its place. Find the field for which that is false, and the smallest length that silently changes the owner id\n"
                                    "without any error. Flag: MOBSEC{<field>_<length>}.\n")
    ev.lab(id="vr-02", title=T("Where does each field end?", "Où s'arrête chaque champ ?"), mode="semi-guided", level=5, skills=["programming", "reversing"], tools=["python3"], minutes=15,
           domain="vuln-research", env="files", concepts=["boundary_analysis", "flawed_assumption", "silent_corruption", "safe_reproduction"],
           objective=T("Compare each length check with the space its field really has, and reproduce the mismatch with a bounded test input.",
                       "Compare chaque contrôle de longueur à la place réelle de son champ, et reproduis l'écart avec une entrée de test bornée."),
           steps=T(["python3 badge_record.py samples/ok.bin: what is normal output?", "For each put() call: the field's offset, its real size (from the layout), and the limit passed",
                    "Which limit is larger than its field? What lies right after that field?", "Build test files with python3 and find the smallest length that changes the owner line without an error"],
                   ["python3 badge_record.py samples/ok.bin : quelle est la sortie normale ?", "Pour chaque appel à put() : la position du champ, sa vraie taille (d'après la disposition) et la limite passée",
                    "Quelle limite dépasse son champ ? Qu'y a-t-il juste après ce champ ?", "Fabrique des fichiers de test avec python3 et trouve la plus petite longueur qui change la ligne owner sans erreur"]),
           hints=T(["The name limit matches its 16 bytes; check the other one.", "A test file: python3 -c \"open('t.bin','wb').write(bytes([1,1])+b'x'+bytes([N])+b'A'*N)\"", "Past 64 bytes Python raises an error; before that, the overflow is silent."],
                   ["La limite du nom correspond à ses 16 octets ; vérifie l'autre.", "Un fichier de test : python3 -c \"open('t.bin','wb').write(bytes([1,1])+b'x'+bytes([N])+b'A'*N)\"", "Au-delà de 64 octets Python lève une erreur ; avant, le débordement est silencieux."]),
           solution=T("The note occupies bytes 16-47 (32 bytes) but put() accepts up to 64. A note of 32 bytes fits exactly; 33 bytes writes one byte into the owner id at offset 48, with no error: the owner line changes. Up to 48 bytes the corruption stays silent; beyond 48 the write leaves the area and raises IndexError (the visible crash). The flawed assumption is that the limit protects the field; the fix is limit=32, ideally derived from the layout instead of repeated by hand. Silent corruption is worse than a crash: tests that only look for errors miss it.",
                      "La note occupe les octets 16-47 (32 octets) mais put() accepte jusqu'à 64. Une note de 32 octets tient exactement ; 33 octets écrivent un octet dans l'identifiant de propriétaire, sans erreur. Jusqu'à 48 octets la corruption reste silencieuse ; au-delà, l'écriture sort de la zone et lève IndexError. Correction : limite 32, idéalement dérivée de la disposition. Une corruption silencieuse est pire qu'un plantage."),
           flag="MOBSEC{note_33}")


HEX_CODEC = r'''/* codec.c: a harmless training library that decodes hexadecimal text. */
#include <stddef.h>

static int nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return 0;
}

size_t decode_hex(const char *s, size_t len, unsigned char *out) {
    size_t i;
    for (i = 0; i < len; i += 2)
        out[i / 2] = (unsigned char)((nibble(s[i]) << 4) | nibble(s[i + 1]));
    return len / 2;
}
'''
HEX_MAIN = r'''/* main.c: reads one "key=HEX" line from a file and decodes the value. Harmless training program. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

size_t decode_hex(const char *s, size_t len, unsigned char *out);

static int parse_line(const char *line) {
    const char *eq = strchr(line, '=');
    if (!eq) return -1;
    size_t n = strcspn(eq + 1, "\r\n");
    char *hex = malloc(n ? n : 1);              /* exactly the hex digits, no terminator */
    unsigned char *out = malloc(n / 2 + 1);
    memcpy(hex, eq + 1, n);
    size_t got = decode_hex(hex, n, out);
    printf("decoded %zu bytes\n", got);
    free(hex);
    free(out);
    return 0;
}

int main(int argc, char **argv) {
    char line[256] = {0};
    FILE *f = fopen(argc > 1 ? argv[1] : "/dev/null", "r");
    if (!f) return 1;
    if (!fgets(line, sizeof line, f)) line[0] = 0;
    fclose(f);
    return parse_line(line) == 0 ? 0 : 2;
}
'''


def root_cause():
    corpus = {"seed_01": "id=00ff10", "seed_02": "key=DEADBEEF", "seed_03": "tag=", "seed_04": "mac=a1b2c3d4e5f6", "seed_05": "pin=0102",
              "seed_06": "nonce=0a1b2c3d4e5f60718", "seed_07": "flags=FFFF0000", "seed_08": "note=6d6f6273"}
    rep = asan_report({"codec.c": HEX_CODEC, "main.c": HEX_MAIN}, "hexparse", {"crash": (corpus["seed_06"] + "\n").encode()})
    for k, v in corpus.items():
        ev.write("vr-03", f"corpus/{k}", v + "\n")
    ev.write("vr-03", "src/codec.c", HEX_CODEC)
    ev.write("vr-03", "src/main.c", HEX_MAIN)
    ev.write("vr-03", "crash_report.txt", "# AddressSanitizer report from a fuzzing run on the build machine (x86-64). Process id, addresses and\n"
                                          "# paths were normalised. The fuzzer did not keep the input that caused it.\n" + rep["crash"])
    ev.write("vr-03", "README.txt", "A harmless training program (C sources in src/), its fuzzing corpus and one crash report whose input was lost.\n"
                                    "Find the root cause and which corpus file reproduces it. Flag: MOBSEC{<corpus file name>}.\n")
    ev.lab(id="vr-03", title=T("The input the fuzzer lost", "L'entrée perdue par le fuzzer"), mode="semi-guided", level=6, skills=["programming", "reversing"], tools=[], minutes=20,
           domain="vuln-research", env="files", concepts=["sanitizer_reports", "code_path_mapping", "root_cause", "input_conditions"],
           objective=T("Map a sanitizer report to the code path, derive the input condition that triggers it, and identify the reproducing input.",
                       "Relie un rapport de sanitizer au chemin de code, déduis la condition d'entrée qui le déclenche et identifie l'entrée qui le reproduit."),
           steps=T(["Read crash_report.txt: what kind of access, of what size, in which function and line, called from where?", "Open that line in src/: which expression reads past the buffer?",
                    "Under which condition on the input does that happen? (look at how the buffer was sized in the caller)", "Which corpus file meets the condition?"],
                   ["Lis crash_report.txt : quel accès, de quelle taille, dans quelle fonction et ligne, appelée d'où ?", "Ouvre cette ligne dans src/ : quelle expression lit au-delà du tampon ?",
                    "Sous quelle condition sur l'entrée cela arrive-t-il ? (regarde comment l'appelant a dimensionné le tampon)", "Quel fichier du corpus remplit la condition ?"]),
           hints=T(["READ of size 1 just after a heap block: one byte too far.", "The loop steps two characters at a time but reads s[i + 1].", "Count the hex digits of each corpus value."],
                   ["READ de taille 1 juste après un bloc de tas : un octet trop loin.", "La boucle avance de deux caractères mais lit s[i + 1].", "Compte les chiffres hexadécimaux de chaque valeur du corpus."]),
           solution=T("The report shows a heap-buffer-overflow READ of size 1 in decode_hex (codec.c, the line reading s[i + 1]) called from parse_line. parse_line allocates exactly n bytes for the digits, without a terminator; decode_hex steps by two while i < len, so for an odd length the last iteration reads s[len], one byte past the block. Only seed_06 has an odd number of digits (17). Root cause: decode_hex accepts odd lengths (and parse_line does not validate them). Fix: reject odd lengths, or loop while i + 1 < len; add seed_06 to the regression corpus.",
                      "Le rapport montre un heap-buffer-overflow READ de taille 1 dans decode_hex (la ligne qui lit s[i + 1]) appelé par parse_line. parse_line alloue exactement n octets sans terminateur ; decode_hex avance de deux tant que i < len, donc pour une longueur impaire le dernier tour lit s[len], un octet après le bloc. Seul seed_06 a un nombre impair de chiffres (17). Correction : refuser les longueurs impaires ; ajouter seed_06 aux tests."),
           flag="MOBSEC{seed_06}")


GATEWAY_PY = '''"""gateway: accepts a request and applies the limits from limits.json before calling the parser."""
import json, os
LIMITS = json.load(open(os.path.join(os.path.dirname(__file__), "..", "limits.json")))


def accept(req):
    if not (1 <= req["count"] <= LIMITS["max_count"]):
        return "rejected by gateway: count"
    if not (1 <= req["size"] <= LIMITS["max_size"]):
        return "rejected by gateway: size"
    return None
'''
PARSER_V1 = '''"""parser v1: reserves room for count items of size bytes, then fills it. Sizes are 16-bit, like the C original."""


def handle(req):
    total = (req["count"] * req["size"]) & 0xFFFF      # the original stores the total in a uint16_t
    area = bytearray(total)
    for i in range(req["count"] * req["size"]):
        area[i] = 0x41                                  # IndexError: write past the reserved area
    return f"stored {req['count']} items"
'''
PARSER_V2 = '''"""parser v2: "fixes the crash from report #4411 by limiting the number of items"."""


def handle(req):
    if req["count"] > 1024:
        return "rejected by parser: too many items"
    total = (req["count"] * req["size"]) & 0xFFFF      # the original stores the total in a uint16_t
    area = bytearray(total)
    for i in range(req["count"] * req["size"]):
        area[i] = 0x41
    return f"stored {req['count']} items"
'''
RUN_PY = '''#!/usr/bin/env python3
"""run.py REQUEST.json: runs the request through the gateway and each parser version; reports what happens."""
import hashlib, importlib.util, json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
def load(path):
    spec = importlib.util.spec_from_file_location(os.path.basename(path)[:-3] + path.split(os.sep)[-2], path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
req = json.load(open(sys.argv[1]))
faults = {}
for v in ("v1", "v2"):
    gw = load(os.path.join(here, v, "gateway.py")); pr = load(os.path.join(here, v, "parser.py"))
    msg = gw.accept(req)
    if msg is None:
        try:
            msg = pr.handle(req)
        except IndexError:
            msg = "FAULT: write past the reserved area"
    faults[v] = msg.startswith("FAULT")
    print(f"{v}: {msg}")
if faults["v2"]:
    print("reproduced on v2; code:", hashlib.sha256(b"vr-04:v2-still-faults").hexdigest()[:12])
'''


def incomplete_fix():
    for v, parser in (("v1", PARSER_V1), ("v2", PARSER_V2)):
        ev.write("vr-04", f"{v}/gateway.py", GATEWAY_PY)
        ev.write("vr-04", f"{v}/parser.py", parser)
    ev.write("vr-04", "limits.json", json.dumps({"max_count": 4096, "max_size": 1024}) + "\n")
    ev.write("vr-04", "run.py", RUN_PY)
    ev.write("vr-04", "report_4411.json", json.dumps({"count": 4096, "size": 1024}) + "\n")
    ev.write("vr-04", "CHANGELOG.txt", "v2: fixes the crash from report #4411 (too many items).\n")
    ev.write("vr-04", "README.txt", "Two versions of a small service (Python models of a C component; they run here). The maintainers say v2\n"
                                    "closes report #4411. python3 run.py report_4411.json shows the original. Is the problem really gone?\n"
                                    "Flag: MOBSEC{vr4_<code that run.py prints>}.\n")
    ev.lab(id="vr-04", title=T("Closed, they said", "Fermé, disaient-ils"), mode="unguided", level=7, skills=["programming", "reversing"], tools=["python3"], minutes=25,
           domain="vuln-research", env="files", concepts=["incomplete_fix", "integer_truncation", "reachability_conditions", "fix_comparison"],
           objective=T("Compare a fix with the root cause across components, find the conditions under which the defect is still reachable, and reproduce it safely.",
                       "Compare une correction à la cause racine à travers les composants, trouve les conditions où le défaut reste atteignable et reproduis-le sans risque."),
           steps={}, hints=T(["Ask what the fix checks, and what actually caused the crash.", "The gateway's limits decide which inputs can reach the parser at all.",
                              "16 bits hold values up to 65535."],
                             ["Demande-toi ce que vérifie la correction, et ce qui a vraiment causé le plantage.", "Les limites de la passerelle décident quelles entrées atteignent le parseur.",
                              "16 bits contiennent des valeurs jusqu'à 65535."]),
           solution=T("The crash comes from the total count × size being truncated to 16 bits: 4096 × 1024 = 4194304 becomes 0, so the reserved area is too small and the fill loop writes past it. v2 limits count to 1024, which blocks the reported input but not the cause. Any request the gateway accepts (size up to 1024) with count ≤ 1024 and count × size ≥ 65536 still truncates: for example count 64, size 1024 (total 0) or count 100, size 700 (70000 → 4464). run.py then shows v2 faulting. Correct fix: compute the total in a wide type and reject totals above the maximum before reserving, and test the boundary (65535, 65536) instead of the reported input only.",
                      "Le plantage vient du total count × size tronqué à 16 bits : 4096 × 1024 devient 0, la zone réservée est trop petite. v2 limite count à 1024, ce qui bloque l'entrée signalée mais pas la cause. Toute requête acceptée par la passerelle (size ≤ 1024) avec count ≤ 1024 et un produit ≥ 65536 tronque encore : par exemple 64 × 1024. Bonne correction : calculer le total dans un type large et le refuser au-delà du maximum, et tester la frontière 65535/65536."),
           flag="MOBSEC{vr4_" + hashlib.sha256(b"vr-04:v2-still-faults").hexdigest()[:12] + "}")


TLV_C = r'''/* tlvlib.c: a harmless training library that reads type-length-value records from memory. Version 2. */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

/* type 0x01: a text value copied into out (outsz bytes, terminated) */
int tlv_string(const uint8_t *buf, size_t len, char *out, size_t outsz) {
    if (len < 3) return -1;
    size_t vlen = (size_t)buf[1] | ((size_t)buf[2] << 8);
    if (3 + vlen > len) return -1;
    if (vlen >= outsz) return -1;          /* v2: was "vlen > outsz" (report A) */
    memcpy(out, buf + 3, vlen);
    out[vlen] = 0;
    return (int)vlen;
}

/* type 0x10: byte 3 holds n, followed by n one-byte counters; returns their sum */
int tlv_sum(const uint8_t *buf, size_t len) {
    if (len < 4) return -1;
    size_t n = buf[3];
    int total = 0;
    for (size_t i = 0; i < n; i++)
        total += buf[4 + i];
    return total;
}
'''
TLV_HARNESS = r'''/* harness.c: feeds one file to the library, as the fuzzer does. Harmless training program. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int tlv_string(const uint8_t *buf, size_t len, char *out, size_t outsz);
int tlv_sum(const uint8_t *buf, size_t len);
int main(int argc, char **argv) {
    FILE *f = fopen(argv[1], "rb");
    if (!f) return 1;
    uint8_t tmp[512];
    size_t n = fread(tmp, 1, sizeof tmp, f);
    fclose(f);
    uint8_t *buf = malloc(n);
    for (size_t i = 0; i < n; i++) buf[i] = tmp[i];
    char name[16];
    int r = buf[0] == 0x01 ? tlv_string(buf, n, name, sizeof name) : tlv_sum(buf, n);
    printf("result %d\n", r);
    free(buf);
    return 0;
}
'''
TLV_MODEL = '''"""tlv_model.py: a line-by-line Python model of tlvlib.c (version 2), with memory accesses checked.
Any access outside a buffer raises Fault instead of reading or writing it. Edit this file to fix the library."""


class Fault(Exception):
    pass


class Buf:
    def __init__(self, data):
        self.data = bytearray(data)

    def __getitem__(self, i):
        if not 0 <= i < len(self.data):
            raise Fault(f"read at {i}, buffer of {len(self.data)}")
        return self.data[i]

    def __setitem__(self, i, v):
        if not 0 <= i < len(self.data):
            raise Fault(f"write at {i}, buffer of {len(self.data)}")
        self.data[i] = v


def tlv_string(buf, length, out, outsz):
    if length < 3:
        return -1
    vlen = buf[1] | (buf[2] << 8)
    if 3 + vlen > length:
        return -1
    if vlen >= outsz:
        return -1
    for i in range(vlen):
        out[i] = buf[3 + i]
    out[vlen] = 0
    return vlen


def tlv_sum(buf, length):
    if length < 4:
        return -1
    n = buf[3]
    total = 0
    for i in range(n):
        total += buf[4 + i]
    return total
'''
VERIFY_PY = '''#!/usr/bin/env python3
"""verify.py: runs tlv_model.py on the crash inputs and on the regression vectors.
Passes when every crash input is rejected (-1) without a Fault and every regression vector still gives its result."""
import hashlib, json, os
import tlv_model as m
here = os.path.dirname(os.path.abspath(__file__))
def run(data):
    buf = m.Buf(data)
    if data[0] == 1:
        return m.tlv_string(buf, len(data), m.Buf(bytes(16)), 16)
    return m.tlv_sum(buf, len(data))
results = []
for name in sorted(os.listdir(os.path.join(here, "crashes"))):
    data = open(os.path.join(here, "crashes", name), "rb").read()
    try:
        r = run(data); ok = r == -1
        print(f"{'ok ' if ok else 'FAIL'}  crash {name}: returned {r}")
    except m.Fault as e:
        ok = False; print(f"FAIL  crash {name}: {e}")
    results.append(ok)
for v in json.load(open(os.path.join(here, "regression.json"))):
    try:
        r = run(bytes.fromhex(v["hex"])); ok = r == v["expect"]
    except m.Fault as e:
        r, ok = str(e), False
    print(f"{'ok ' if ok else 'FAIL'}  regression {v['name']}: {r} (expected {v['expect']})")
    results.append(ok)
print("verification code:", hashlib.sha256(f"vr-05:{json.dumps(results)}".encode()).hexdigest()[:12]) if all(results) else print("not yet")
'''


def research_case():
    crash_a = bytes([0x01, 16, 0]) + b"ABCDEFGHIJKLMNOP"         # vlen == outsz: write of the terminator past name[16] (v1)
    crash_b = bytes([0x10, 0, 0, 40]) + bytes(range(1, 9))        # n = 40 counters, only 8 present: read past the buffer
    v1 = TLV_C.replace("if (vlen >= outsz) return -1;          /* v2: was \"vlen > outsz\" (report A) */", "if (vlen > outsz) return -1;")
    rep_a = asan_report({"tlvlib.c": v1, "harness.c": TLV_HARNESS}, "tlvfuzz", {"a": crash_a})["a"]
    rep_b = asan_report({"tlvlib.c": TLV_C, "harness.c": TLV_HARNESS}, "tlvfuzz", {"b": crash_b})["b"]
    ev.write("vr-05", "src/tlvlib.c", TLV_C)
    ev.write("vr-05", "src/harness.c", TLV_HARNESS)
    ev.write("vr-05", "patches/v2.diff", "--- tlvlib.c (v1)\n+++ tlvlib.c (v2)\n@@ tlv_string @@\n-    if (vlen > outsz) return -1;\n+    if (vlen >= outsz) return -1;          /* v2: was \"vlen > outsz\" (report A) */\n")
    ev.write("vr-05", "reports/report_A.txt", "# AddressSanitizer, build machine, library v1 (normalised)\n" + rep_a)
    ev.write("vr-05", "reports/report_B.txt", "# AddressSanitizer, build machine, library v2 (normalised)\n" + rep_b)
    ev.write("vr-05", "crashes/a.bin", crash_a)
    ev.write("vr-05", "crashes/b.bin", crash_b)
    ev.write("vr-05", "regression.json", json.dumps([{"name": "short text", "hex": "010500" + b"hello".hex(), "expect": 5},
                                                    {"name": "full text", "hex": "010f00" + b"fifteen-chars!!".hex(), "expect": 15},
                                                    {"name": "three counters", "hex": "10000003010203", "expect": 6},
                                                    {"name": "no counters", "hex": "10000000", "expect": 0}], indent=1) + "\n")
    ev.write("vr-05", "tlv_model.py", TLV_MODEL)
    ev.write("vr-05", "verify.py", VERIFY_PY)
    ev.write("vr-05", "advisory.md", template("Advisory", [("Summary", "what is wrong, in two sentences"), ("Affected versions", "and how you know"),
                                                           ("Root cause", "each defect, function and condition"), ("Reproduction", "inputs and observed reports"),
                                                           ("Impact", "what an attacker controlling the input could cause, and what limits it"),
                                                           ("Fix and verification", "your change and how it was verified")]))
    ev.write("vr-05", "form_check.py", FORM_CHECK)
    ev.write("vr-05", "README.txt", "Maintainers of a small library (harmless, fictional) shipped version 2 after report A. Report B arrived since.\n"
                                    "The C code was built and run on the build machine; tlv_model.py is a faithful Python model that runs here.\n"
                                    "Deliverables: checkpoints in the app; advisory.md (python3 form_check.py advisory.md Summary 'Affected versions'\n"
                                    "'Root cause' Reproduction Impact 'Fix and verification'); a fixed tlv_model.py that passes python3 verify.py.\n"
                                    "Flag: MOBSEC{vr5_<code verify.py prints>}.\n")
    n = 6
    ev.lab(id="vr-05", title=T("Report B", "Le rapport B"), mode="unguided", level=7, skills=["programming", "reversing"], tools=["python3"], minutes=50,
           domain="vuln-research", env="files", simulation=True, concepts=["root_cause_analysis", "patch_review", "reproduction", "impact", "fix_verification", "advisory"],
           objective=T("Analyse two crash reports against a patched library, explain each root cause and the patch's limits, fix and verify, and write an advisory.",
                       "Analyse deux rapports de plantage face à une bibliothèque corrigée, explique chaque cause et les limites du correctif, corrige, vérifie et rédige un avis."),
           steps={}, hints=T(["One report predates the patch, one does not: read which version each concerns.", "A patch fixes a line; the same kind of mistake can live in a neighbouring function.",
                              "Run python3 verify.py before changing anything: it shows what is still wrong."],
                             ["Un rapport précède le correctif, l'autre non : lis quelle version chacun concerne.", "Un correctif répare une ligne ; la même erreur peut vivre dans une fonction voisine.",
                              "Lance python3 verify.py avant de changer quoi que ce soit : il montre ce qui ne va pas."]),
           solution=T("Report A (v1): stack-buffer-overflow WRITE of size 1 in tlv_string: with vlen equal to outsz (16) the copy fills name and out[vlen] = 0 writes one byte past it; v2's >= check fixes it. Report B (v2): heap-buffer-overflow READ in tlv_sum: n comes from the input (40) and the loop reads buf[4 + i] without checking 4 + n <= len, so it reads past the 12-byte buffer; v2 did not touch it. Impact: out-of-bounds read of up to 255 bytes after the record (information disclosure, crash), reachable by anyone who can send a record. Fix: in tlv_sum, return -1 when 4 + n > len; verify.py then rejects both crash inputs and keeps the four regression results. Advisory: affected v1 (A and B) and v2 (B), fixed in the next version.",
                      "Rapport A (v1) : écriture d'un octet au-delà de name dans tlv_string quand vlen vaut outsz ; corrigé en v2. Rapport B (v2) : lecture au-delà du tampon dans tlv_sum : n vient de l'entrée et la boucle lit buf[4 + i] sans vérifier 4 + n <= len ; v2 n'y a pas touché. Impact : lecture hors limites jusqu'à 255 octets (fuite, plantage). Correction : dans tlv_sum, renvoyer -1 si 4 + n > len ; verify.py passe alors."),
           flag="MOBSEC{vr5_" + code_for("vr-05", [True] * n) + "}",
           stages=[mx.stage("first", "Which function does the report on version 1 point to? (name)", "Vers quelle fonction pointe le rapport sur la version 1 ? (nom)", ["tlv_string"]),
                   mx.stage("left", "Which function did version 2 leave unprotected? (name)", "Quelle fonction la version 2 a-t-elle laissée sans protection ? (nom)", ["tlv_sum"]),
                   mx.stage("kind", "Is the second problem a read or a write? (one word)", "Le second problème est-il une lecture ou une écriture ? (read ou write)", ["read"])])


# -------------------------------------------------------------------- binary exploitation ----

BADGE_C = r'''#include <stdio.h>
#include <string.h>
/* Harmless training program: formats a visitor badge line. */
int format_badge(const char *name, int floor, long visitor_id) {
    long id = visitor_id;
    int count = floor;
    char name_buf[24];
    strncpy(name_buf, name, sizeof name_buf - 1);
    name_buf[sizeof name_buf - 1] = 0;
    printf("%s floor %d id %ld\n", name_buf, count, id);
    return count;
}
int main(void) { return format_badge("visitor", 3, 1001) == 3 ? 0 : 1; }
'''


def stack_layout():
    binary, lst = compile_c({"badge.c": BADGE_C}, "badge", ["-fno-stack-protector", "-no-pie", "-fno-pie"], ["format_badge"])
    ev.write("bx-02", "badge", binary, mode=0o755)
    ev.write("bx-02", "badge.c", BADGE_C)
    ev.write("bx-02", "listing_format_badge.txt", lst)
    ev.write("bx-02", "README.txt", "A harmless training program, its source, and the x86-64 disassembly of format_badge (the phone is arm64: read the\n"
                                    "listing, do not try to run it). Draw the function's stack frame. Which local variable sits just above name_buf\n"
                                    "(at the next higher address), and how many bytes are there from the start of name_buf to the saved return address?\n"
                                    "Flag: MOBSEC{<variable>_<bytes, decimal>}.\n")
    # derive the answer from the real listing
    off = {m.group(2): int(m.group(1), 16) for m in re.finditer(r"\[rbp-0x([0-9a-f]+)\],(e?[a-z0-9]+)", lst)}
    nb = int(re.search(r"lea\s+\w+,\[rbp-0x([0-9a-f]+)\]", lst).group(1), 16)
    stores = re.findall(r"mov\s+(?:QWORD|DWORD) PTR \[rbp-0x([0-9a-f]+)\],(\w+)", lst)
    # locals: id from the third argument (rdx path), count from the second (esi path): read their final slots
    loc = {}
    for slot, reg in stores:
        loc.setdefault(reg, []).append(int(slot, 16))
    above = [o for o in sorted({int(s, 16) for s, _ in stores}) if o < nb]
    nearest = max(above)
    var = None
    for line in lst.splitlines():
        m = re.search(r"mov\s+(QWORD|DWORD) PTR \[rbp-0x([0-9a-f]+)\],(\w+)", line)
        if m and int(m.group(2), 16) == nearest:
            var = "id" if m.group(1) == "QWORD" else "count"
    flag = f"MOBSEC{{{var}_{nb + 8}}}"
    ev.lab(id="bx-02", title=T("Draw the frame", "Dessine le cadre"), mode="semi-guided", level=5, skills=["programming", "reversing"], tools=["strings"], minutes=20,
           domain="binary-exploitation", env="files", concepts=["stack_frame", "calling_convention", "saved_return_address", "local_layout"],
           objective=T("Reconstruct a function's stack frame from its disassembly: arguments, locals, saved frame pointer and return address.",
                       "Reconstruis le cadre de pile d'une fonction depuis son désassemblage : arguments, variables locales, pointeur de cadre sauvegardé et adresse de retour."),
           steps=T(["Prologue: push rbp; mov rbp,rsp; sub rsp,N. Where is the saved rbp, and the return address, relative to rbp?",
                    "Arguments arrive in rdi, rsi, rdx (System V x86-64). Follow each one to the stack slot it is stored in",
                    "Which slot is name_buf? (it is the address passed to strncpy as the first argument)", "Sort all slots by address; what is just above name_buf, and how far is rbp+8 from it?"],
                   ["Prologue : push rbp ; mov rbp,rsp ; sub rsp,N. Où sont le rbp sauvegardé et l'adresse de retour, par rapport à rbp ?",
                    "Les arguments arrivent dans rdi, rsi, rdx (System V x86-64). Suis chacun jusqu'à son emplacement sur la pile",
                    "Quel emplacement est name_buf ? (c'est l'adresse passée à strncpy en premier argument)", "Trie les emplacements par adresse ; qu'y a-t-il juste au-dessus de name_buf, et à quelle distance est rbp+8 ?"]),
           hints=T(["Higher addresses are closer to rbp: rbp-0x8 is above rbp-0x10.", "QWORD stores are 8-byte values (long), DWORD stores 4-byte values (int).", "The return address is at rbp+8; the saved rbp at rbp."],
                   ["Les adresses plus hautes sont plus près de rbp : rbp-0x8 est au-dessus de rbp-0x10.", "Les QWORD font 8 octets (long), les DWORD 4 octets (int).", "L'adresse de retour est à rbp+8 ; le rbp sauvegardé à rbp."]),
           solution=T(f"The prologue saves rbp and reserves the frame. The arguments are first spilled to their own slots, then copied into the locals id (QWORD, from rdx) and count (DWORD, from esi). strncpy's first argument is lea rax,[rbp-0x{nb:x}]: name_buf, 24 bytes, ending at rbp-0x{nb - 24:x}. Sorting slots by address, the nearest one above name_buf is {var}. From the start of name_buf to the saved rbp there are 0x{nb:x} = {nb} bytes, plus 8 for the saved rbp: the return address is {nb + 8} bytes above name_buf. This is why an unchecked copy into name_buf would first corrupt {var}, then the saved rbp, then the return address; here strncpy is bounded, so the program is safe.",
                      f"Le prologue sauve rbp et réserve le cadre. Les arguments sont d'abord rangés, puis copiés dans id (QWORD, depuis rdx) et count (DWORD, depuis esi). Le premier argument de strncpy est lea rax,[rbp-0x{nb:x}] : name_buf, 24 octets. L'emplacement le plus proche au-dessus est {var}. Du début de name_buf au rbp sauvegardé : {nb} octets, plus 8 : l'adresse de retour est à {nb + 8} octets. Une copie non bornée corromprait d'abord {var}, puis rbp, puis l'adresse de retour ; ici strncpy est borné."),
           flag=flag)
    return var, nb


RECORD_C = r'''#include <stdint.h>
#include <string.h>
/* Harmless training code: reads a label record from memory (no files, no network). */
#define REQUIRE_PIN 0x1u
struct record { char label[64]; uint32_t flags; };

int parse_record(struct record *r, const uint8_t *in) {
    int16_t len = (int16_t)(in[0] | (in[1] << 8));   /* little-endian length */
    if (len > 64) return -1;                          /* "labels are at most 64 bytes" */
    memcpy(r->label, in + 2, (size_t)len);
    r->label[len] = 0;
    return 0;
}
int main(void) {
    struct record r = { "", REQUIRE_PIN };
    const uint8_t ok[] = { 5, 0, 'h', 'e', 'l', 'l', 'o' };
    return parse_record(&r, ok);
}
'''
RECORD_MODEL = '''#!/usr/bin/env python3
"""record_model.py HEXHEADER: a faithful Python model of parse_record() on a 68-byte struct
(label[64] then flags, 4 bytes little-endian, starting with REQUIRE_PIN set). It never touches real memory:
a copy that would leave the struct is reported as a FAULT. The label content is irrelevant, only the length.
Example: python3 record_model.py 0500"""
import struct, sys

hdr = bytes.fromhex(sys.argv[1])
raw = hdr[0] | (hdr[1] << 8)
length = raw - 0x10000 if raw & 0x8000 else raw        # int16_t
mem = bytearray(64) + struct.pack("<I", 1)
if length > 64:
    print(f"length {length}: rejected"); sys.exit()
size = length % (1 << 64)                                # (size_t)len
if size > len(mem):
    print(f"length {length}: accepted; memcpy of {size} bytes -> FAULT, the copy runs far past the struct"); sys.exit()
mem[length] = 0                                          # r->label[len] = 0
flags = struct.unpack("<I", mem[64:68])[0]
print(f"length {length}: accepted; flags now 0x{flags:08x}" + ("  (REQUIRE_PIN lost)" if not flags & 1 else ""))
'''


def boundaries():
    binary, lst = compile_c({"record.c": RECORD_C}, "record", ["-fno-stack-protector", "-no-pie", "-fno-pie"], ["parse_record"])
    ev.write("bx-03", "record.c", RECORD_C)
    ev.write("bx-03", "listing_parse_record.txt", lst)
    ev.write("bx-03", "record_model.py", RECORD_MODEL)
    ev.write("bx-03", "README.txt", "Training code that parses a label record (C source, its x86-64 listing, and a Python model that runs here and only\n"
                                    "reports what would happen). The length check looks right. Find (1) the smallest 16-bit header value, as four hex digits\n"
                                    "in the order the number is written (not the byte order), that passes the check and makes the copy run away, and (2) the\n"
                                    "largest accepted length that silently disables the PIN requirement. Flag: MOBSEC{<value>_<length>}.\n")
    ev.lab(id="bx-03", title=T("The check that looks right", "Le contrôle qui semble juste"), mode="semi-guided", level=6, skills=["programming", "reversing"], tools=["python3"], minutes=25,
           domain="binary-exploitation", env="files", concepts=["signedness", "integer_conversion", "off_by_one", "adjacent_field_corruption"],
           objective=T("Find how a signed length and an off-by-one defeat a bounds check, and what each does to adjacent data and program behaviour.",
                       "Trouve comment une longueur signée et une erreur d'un octet contournent un contrôle de bornes, et ce que chacune fait aux données voisines et au comportement."),
           steps=T(["Read parse_record: what type is len, and what happens to a negative len in memcpy's size_t?", "In the listing, find the comparison and its jump: is it signed (jle/jg) or unsigned (jbe/ja)?",
                    "python3 record_model.py with a few headers (bytes are little-endian: 0500 is 5)", "Which accepted length writes the terminator into flags?"],
                   ["Lis parse_record : quel est le type de len, et que devient un len négatif dans le size_t de memcpy ?", "Dans le listing, trouve la comparaison et son saut : signé (jle/jg) ou non signé (jbe/ja) ?",
                    "python3 record_model.py avec quelques en-têtes (octets en petit-boutiste : 0500 vaut 5)", "Quelle longueur acceptée écrit le terminateur dans flags ?"]),
           hints=T(["int16_t holds -32768..32767; the top bit makes it negative.", "A negative length passes 'len > 64' and becomes a huge size_t.", "label has 64 bytes: index 64 is the first byte after it."],
                   ["int16_t va de -32768 à 32767 ; le bit de poids fort le rend négatif.", "Une longueur négative passe 'len > 64' et devient un size_t énorme.", "label a 64 octets : l'indice 64 est le premier octet après."]),
           solution=T("len is int16_t and the comparison is signed (the listing uses a signed jump), so any header with the top bit set (0x8000 to 0xFFFF) is negative, passes 'len > 64', and becomes an enormous size_t in memcpy: the copy runs far past the struct (crash, or worse in a real program). The smallest such value is 0x8000 (bytes 00 80). Separately, len = 64 is accepted, the copy fills label exactly, and label[64] = 0 writes into the first byte of flags, clearing REQUIRE_PIN: no crash, but the PIN check is silently off. Fixes: an unsigned length type, the check 'len >= sizeof label' (room for the terminator), and tests at the boundaries 63, 64, 0x7FFF, 0x8000.",
                      "len est un int16_t et la comparaison est signée, donc tout en-tête avec le bit de poids fort (0x8000 à 0xFFFF) est négatif, passe 'len > 64' et devient un size_t énorme : la copie part très loin. La plus petite valeur est 0x8000. Par ailleurs, len = 64 est accepté et label[64] = 0 écrit dans le premier octet de flags, ce qui efface REQUIRE_PIN : pas de plantage, mais le code PIN est désactivé. Corrections : type non signé, contrôle 'len >= sizeof label', tests aux frontières."),
           flag="MOBSEC{8000_64}")


GREET_C = r'''#include <stdio.h>
#include <string.h>
/* Harmless training program: greets a name given on the command line. */
void greet(const char *who) {
    char buf[32];
    strcpy(buf, who);                 /* the bug under study: no bound */
    printf("hello %s\n", buf);
}
int main(int argc, char **argv) { greet(argc > 1 ? argv[1] : "world"); return 0; }
'''


def mitigations():
    builds = {"1": ["-fstack-protector-strong", "-fpie", "-pie", "-Wl,-z,noexecstack"], "2": ["-fno-stack-protector", "-fpie", "-pie", "-Wl,-z,noexecstack"],
              "3": ["-fno-stack-protector", "-fno-pie", "-no-pie", "-Wl,-z,noexecstack"], "4": ["-fstack-protector-strong", "-fno-pie", "-no-pie", "-Wl,-z,execstack"]}
    mains = {}
    for b, flags in builds.items():
        binary, _ = compile_c({"greet.c": GREET_C}, "greet", flags)
        ev.write("bx-04", f"builds/{b}/greet", binary, mode=0o755)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "g")
            open(p, "wb").write(binary)
            sym = subprocess.run(["readelf", "-sW", p], capture_output=True, text=True).stdout
            mains[b] = [l.split()[1] for l in sym.splitlines() if l.strip().endswith(" main")][0].lstrip("0")
    ev.write("bx-04", "greet.c", GREET_C)
    ev.write("bx-04", "crashes.txt", "# Illustrative records (generated for training): the same 120-character argument given to each build\n"
                                     "run-a: *** stack smashing detected ***: terminated (SIGABRT before greet returned)\n"
                                     "run-b: SIGSEGV in greet at ret, return address overwritten\n"
                                     "run-c: SIGSEGV in greet at ret, return address overwritten\n"
                                     "run-d: *** stack smashing detected ***: terminated (SIGABRT before greet returned)\n")
    ev.write("bx-04", "two_runs.txt", "# Illustrative: address of main printed by each build in two runs on a system with ASLR enabled\n"
                                      + "".join(f"build {b}: run 1 {'0x5' + str(5 + int(b)) + 'a1c2e3d' + mains[b][-3:] if b in '12' else '0x' + mains[b]}   "
                                                f"run 2 {'0x5' + str(6 + int(b)) + 'f40b71e' + mains[b][-3:] if b in '12' else '0x' + mains[b]}\n" for b in builds))
    ev.write("bx-04", "README.txt", "One harmless program built four ways (x86-64; inspect with readelf here, do not run on the phone). An auditor asks:\n"
                                    "in which build could an attacker who learned an address in the program once rely on it on every run, while the\n"
                                    "overwrite in greet goes unnoticed until the function returns? Flag: MOBSEC{<build number>_<address of main in that\n"
                                    "build, hex without 0x>}.\n")
    ev.lab(id="bx-04", title=T("Four builds, one bug", "Quatre builds, un bogue"), mode="unguided", level=7, skills=["programming", "reversing"], tools=["strings"], minutes=25,
           domain="binary-exploitation", env="files", concepts=["stack_canary", "nx", "pie_aslr", "code_reuse", "mitigation_evidence"],
           objective=T("Read the mitigations of several builds from the binaries themselves, match them with crash and address evidence, and judge which combination leaves the bug most usable.",
                       "Lis les protections de plusieurs builds dans les binaires eux-mêmes, relie-les aux plantages et aux adresses, et juge quelle combinaison laisse le bogue le plus exploitable."),
           steps={}, hints=T(["Each protection leaves a trace in the file: a symbol, a header type, a program header flag.", "A program whose own addresses never move across runs is not position-independent.",
                              "Only some builds notice the overwrite before returning."],
                             ["Chaque protection laisse une trace dans le fichier : un symbole, un type d'en-tête, un drapeau d'en-tête de programme.", "Un programme dont les adresses ne bougent jamais n'est pas indépendant de la position.",
                              "Seuls certains builds remarquent l'écrasement avant de revenir."]),
           solution=T(f"readelf -h shows Type DYN for builds 1 and 2 (position-independent: ASLR moves them, as two_runs.txt shows) and EXEC for 3 and 4 (fixed addresses). readelf -sW shows __stack_chk_fail in 1 and 4 (canary: 'stack smashing detected' before greet returns, runs a and d). readelf -lW shows GNU_STACK RWE (executable stack) only in build 4. Build 3 has no canary and fixed addresses (NX is on): the overwrite reaches the return address unnoticed, and code already in the program stays at the same address (main at 0x{mains['3']}) on every run, which is exactly what code-reuse techniques need. NX alone stops injected code, not reused code. Fix the strcpy first; then build with canary, PIE and NX everywhere.",
                      f"readelf -h montre DYN pour 1 et 2 (indépendants de la position : l'ASLR les déplace) et EXEC pour 3 et 4. __stack_chk_fail est présent dans 1 et 4 (canari : « stack smashing detected »). GNU_STACK RWE seulement dans 4. Le build 3 n'a pas de canari et des adresses fixes (NX actif) : l'écrasement atteint l'adresse de retour sans être vu, et le code du programme reste à la même adresse (main à 0x{mains['3']}), ce dont la réutilisation de code a besoin. Corriger strcpy d'abord, puis tout compiler avec canari, PIE et NX."),
           flag=f"MOBSEC{{3_{mains['3']}}}")
    return mains


READER_C = r'''#include <stdio.h>
#include <stdlib.h>
#include <string.h>
/* badge-reader: harmless training program. Reads a PIN line and reports through a callback. */
struct session {
    char pin_buf[16];
    void (*on_done)(const char *msg);
    int attempts;
};
static void log_done(const char *msg) { printf("done: %s\n", msg); }
int read_pin(struct session *s, const char *line) {
    strcpy(s->pin_buf, line);           /* line comes from the keypad serial port */
    s->attempts++;
    s->on_done("pin read");
    return 0;
}
int main(int argc, char **argv) {
    struct session *s = calloc(1, sizeof *s);
    if (!s) return 1;
    s->on_done = log_done;
    FILE *f = argc > 1 ? fopen(argv[1], "r") : NULL;
    char line[256] = "1234";
    if (f) { if (!fgets(line, sizeof line, f)) line[0] = 0; fclose(f); line[strcspn(line, "\n")] = 0; }
    read_pin(s, line);
    free(s);
    return 0;
}
'''


def binary_case():
    binary, lst = compile_c({"reader.c": READER_C}, "badge-reader", ["-fstack-protector-strong", "-fpie", "-pie", "-Wl,-z,noexecstack", "-Wl,-z,relro,-z,now"], ["read_pin"])
    rep = asan_report({"reader.c": READER_C}, "badge-reader", {"long": b"9" * 40 + b"\n"})["long"]
    ev.write("bx-05", "badge-reader", binary, mode=0o755)
    ev.write("bx-05", "listing_read_pin.txt", lst)
    ev.write("bx-05", "reader.c", READER_C)
    ev.write("bx-05", "build_flags.txt", "gcc -O0 -fstack-protector-strong -fpie -pie -Wl,-z,noexecstack -Wl,-z,relro,-z,now reader.c\n")
    ev.write("bx-05", "reports/sanitizer_40_digits.txt", "# AddressSanitizer, build machine: a 40-digit keypad line (normalised)\n" + rep)
    ev.write("bx-05", "reports/field_notes.txt", "Field reports (fictional): readers crash when a keypad is held down; one log shows the crash on an indirect\n"
                                                 "call in read_pin to an address made of 0x39 bytes ('9' characters). Keypad lines are up to 32 characters.\n")
    catalog = [("M01", "Copy at most sizeof pin_buf - 1 bytes and terminate (or reject longer lines)"), ("M02", "Validate keypad lines: digits only, at most 15"),
               ("M03", "Add the 40-digit line to the regression tests and fuzz read_pin"), ("M04", "Move on_done out of the writable session, or call log_done directly"),
               ("M05", "Rely on the stack protector already enabled"), ("M06", "Catch SIGSEGV and restart the reader silently"),
               ("M07", "Disable ASLR on the readers so crashes are reproducible"), ("M08", "Build with control-flow protection (-fcf-protection) as defence in depth")]
    flag = remediation("bx-05", ["M01", "M02", "M03", "M04"], ["M05", "M06", "M07"], catalog)
    ev.write("bx-05", "security_report.md", template("Security report", [("Summary", "the defect and its consequence"), ("Root cause", "function, line and condition"),
                                                                       ("Exploitability", "what an attacker controlling the keypad line could achieve, and which protections apply or not"),
                                                                       ("Evidence", "listing, sanitizer report, field notes"), ("Remediation", "the plan, ordered")]))
    ev.write("bx-05", "form_check.py", FORM_CHECK)
    ev.write("bx-05", "README.txt", "Door badge readers (fictional, harmless training program) crash in the field. You have the source, the build flags,\n"
                                    "the x86-64 binary and listing (inspect, do not run on the phone), a sanitizer report from the build machine and field notes.\n"
                                    "Deliverables: checkpoints in the app; security_report.md (python3 form_check.py security_report.md Summary 'Root cause'\n"
                                    "Exploitability Evidence Remediation); remediation_plan.txt checked by python3 remediation_check.py.\n"
                                    "Flag: MOBSEC{bx05_<code printed when the plan is sound>}.\n")
    ev.lab(id="bx-05", title=T("Readers that crash", "Des lecteurs qui plantent"), mode="unguided", level=7, skills=["programming", "reversing"], tools=["strings"], minutes=50,
           domain="binary-exploitation", env="files", simulation=True, concepts=["heap_object_overflow", "function_pointer_corruption", "mitigation_limits", "exploitability_assessment", "remediation"],
           objective=T("Investigate field crashes in a hardened build: root cause, what the overflow reaches, which protections apply, and a remediation plan supported by evidence.",
                       "Enquête sur des plantages dans un build durci : cause, ce que le débordement atteint, quelles protections s'appliquent, et un plan de remédiation appuyé par les preuves."),
           steps={}, hints=T(["Start with where the data lives: on the stack, or somewhere else?", "Look at what comes right after the buffer in the same structure, and when it is used.",
                              "A protection only helps if it guards the place that is overwritten."],
                             ["Commence par l'endroit où vivent les données : sur la pile, ou ailleurs ?", "Regarde ce qui suit le tampon dans la même structure, et quand c'est utilisé.",
                              "Une protection n'aide que si elle garde l'endroit écrasé."]),
           solution=T("read_pin copies the keypad line with strcpy into pin_buf[16] inside a heap-allocated session. The next field is the function pointer on_done, called right after the copy. A line of 17-24 characters overwrites on_done inside the same object (no sanitizer or canary notices); the indirect call then jumps to an address built from the input: the field note's 0x39 bytes are '9' digits. 40 digits run past the object, which the sanitizer reports as a heap-buffer-overflow WRITE in strcpy called from read_pin. The stack protector does not apply (nothing on the stack is overwritten), NX and full RELRO do not prevent an overwritten pointer being called, and PIE/ASLR only make useful addresses harder to know: an attacker controlling the keypad line controls an indirect call target. Plan: M01, M02, M03, M04 (M08 helpful); not M05 (does not cover the heap), M06 (hides crashes), M07 (weakens every reader).",
                      "read_pin copie la ligne du clavier avec strcpy dans pin_buf[16] d'une session allouée sur le tas. Le champ suivant est le pointeur de fonction on_done, appelé juste après. 17 à 24 caractères écrasent on_done dans le même objet ; l'appel indirect saute alors vers une adresse faite de l'entrée (les 0x39 sont des '9'). 40 chiffres sortent de l'objet : le sanitizer le signale. Le canari ne s'applique pas, NX et RELRO n'empêchent pas l'appel d'un pointeur écrasé, PIE/ASLR rendent seulement les adresses plus difficiles à connaître. Plan : M01-M04 (M08 utile) ; pas M05, M06, M07."),
           flag=flag,
           stages=[mx.stage("where", "In which function is the unbounded copy? (name)", "Dans quelle fonction est la copie non bornée ? (nom)", ["read_pin"]),
                   mx.stage("next", "Which field is overwritten first after the buffer? (name)", "Quel champ est écrasé en premier après le tampon ? (nom)", ["on_done"]),
                   mx.stage("canary", "Does the stack protector stop this overwrite? (yes or no)", "La protection de pile arrête-t-elle cet écrasement ? (yes ou no)", ["no"])])


# ------------------------------------------------------------------ threat intelligence ----

LIST_CODE = r'''#!/usr/bin/env python3
"""list_code.py actionable.txt: normalises your list (lower case, refanged, no trailing dot, duplicates removed)
and prints a code for it. Only the list the policy calls for gives the accepted code."""
import hashlib, sys
items = set()
for line in open(sys.argv[1] if len(sys.argv) > 1 else "actionable.txt"):
    v = line.split("#")[0].strip().lower().replace("[.]", ".").replace("hxxp", "http").rstrip(".")
    if v:
        items.add(v)
print(len(items), "entries")
print("code: MOBSEC{ti_" + hashlib.sha256("\n".join(sorted(items)).encode()).hexdigest()[:16] + "}")
'''


def intel_feeds():
    ev.write("ti-01", "feeds/partner_cert.csv", "type,value,last_seen,confidence\ndomain,Invoice-Check.example.invalid,2026-12-12,90\n"
                                                "ipv4,203.0.113.99,2026-12-10,85\ndomain,old-c2.example.invalid,2026-08-01,90\ndomain,cdn.example.invalid,2026-12-14,40\n"
                                                "url,http://pay-portal.example.invalid/login.php,2026-12-15,75\n")
    ev.write("ti-01", "feeds/vendor.json", json.dumps([{"indicator": "invoice-check.example.invalid.", "kind": "domain", "seen": "2026-12-14", "score": 80},
                                                       {"indicator": "198.51.100.4", "kind": "ip", "seen": "2026-12-15", "score": 30, "note": "sinkholed by the vendor"},
                                                       {"indicator": "files.example.invalid", "kind": "domain", "seen": "2026-12-13", "score": 75},
                                                       {"indicator": "198.51.100.77", "kind": "ip", "seen": "2026-12-11", "score": 55}], indent=1) + "\n")
    ev.write("ti-01", "feeds/community_paste.txt", "# copied from a public paste, author unknown\nhxxp://pay-portal[.]example[.]invalid/login.php\n198.51.100[.]77\n"
                                                   "stats-sync[.]example[.]invalid\nhxxps://files[.]example[.]invalid/s/x\n")
    ev.write("ti-01", "allowlist.txt", "files.example.invalid   # the company's own file-sharing service\nupdates.example.invalid\n")
    ev.write("ti-01", "policy.md", "# Blocking policy (today is 2026-12-16)\n\n1. Normalise: lower case, refang ([.] → ., hxxp → http), no trailing dot; a URL is blocked by its host name.\n"
                                   "2. Drop anything on the allowlist, and anything last seen more than 30 days ago.\n"
                                   "3. Drop anything a source marks as sinkholed.\n"
                                   "4. Keep an entry if one source rated A or B gives it confidence/score 70 or more, or if two different sources report it.\n\n"
                                   "Source ratings: partner_cert A, vendor B, community_paste E (unknown).\n\nWrite one entry per line in actionable.txt, then python3 list_code.py.\n")
    ev.write("ti-01", "list_code.py", LIST_CODE)
    ev.write("ti-01", "README.txt", "Three intelligence feeds (fictional) and the team's blocking policy. Build the list the policy calls for.\n"
                                    "Flag: the code python3 list_code.py prints for your actionable.txt.\n")
    good = ["invoice-check.example.invalid", "203.0.113.99", "pay-portal.example.invalid", "198.51.100.77"]
    flag = "MOBSEC{ti_" + hashlib.sha256("\n".join(sorted(good)).encode()).hexdigest()[:16] + "}"
    ev.lab(id="ti-01", title=T("Three feeds, one block list", "Trois flux, une liste de blocage"), mode="semi-guided", level=3, skills=["soc", "malware"], tools=["jq"], minutes=20,
           domain="threat-intel", env="synthetic", concepts=["normalisation", "source_reliability", "confidence", "indicator_decay", "allowlisting"],
           objective=T("Normalise indicators from several sources and keep only those a written policy supports: reliable, recent, corroborated and not allowlisted.",
                       "Normalise les indicateurs de plusieurs sources et garde seulement ceux qu'une politique écrite justifie : fiables, récents, corroborés et non autorisés."),
           steps=T(["List every indicator from the three feeds in one form (refang, lower case, host of each URL)", "Remove allowlisted, older than 30 days and sinkholed entries",
                    "For each remaining entry: which sources report it, with which rating and score?", "Keep what rule 4 allows; write actionable.txt and run python3 list_code.py"],
                   ["Liste chaque indicateur des trois flux sous une seule forme (refangé, minuscules, hôte de chaque URL)", "Retire les entrées autorisées, plus vieilles que 30 jours et neutralisées",
                    "Pour chaque entrée restante : quelles sources, quelle cote, quel score ?", "Garde ce que la règle 4 permet ; écris actionable.txt et lance python3 list_code.py"]),
           hints=T(["Invoice-Check.example.invalid and invoice-check.example.invalid. are the same domain.", "A single unknown source is never enough on its own.",
                    "Two sources agreeing can lift an entry below the score threshold."],
                   ["Invoice-Check.example.invalid et invoice-check.example.invalid. sont le même domaine.", "Une seule source inconnue ne suffit jamais seule.",
                    "Deux sources d'accord peuvent retenir une entrée sous le seuil de score."]),
           solution=T("After normalisation: invoice-check.example.invalid (A 90, B 80: keep), 203.0.113.99 (A 85: keep), old-c2 (last seen August: stale, drop), cdn.example.invalid (A 40, one source: drop), pay-portal.example.invalid (A 75 and the paste: keep), 198.51.100.4 (sinkholed: drop), files.example.invalid (allowlisted, the company's own service: drop even though two sources list it), 198.51.100.77 (B 55 but also in the paste: two sources, keep), stats-sync (paste only, unknown source: drop). Four entries. Reliability, recency and corroboration are separate questions; an allowlist protects against blocking yourself.",
                      "Après normalisation : invoice-check (A 90, B 80 : garder), 203.0.113.99 (A 85 : garder), old-c2 (août : périmé), cdn (A 40, une source : retirer), pay-portal (A 75 et la copie : garder), 198.51.100.4 (neutralisé : retirer), files.example.invalid (autorisé : retirer malgré deux sources), 198.51.100.77 (B 55 mais aussi dans la copie : deux sources, garder), stats-sync (copie seule : retirer). Quatre entrées."),
           flag=flag)


if __name__ == "__main__":
    build(IDS, [recon_surface, attack_paths, detection_gaps, engagement, boundary_bug, root_cause, incomplete_fix, research_case,
                stack_layout, boundaries, mitigations, binary_case, intel_feeds])
