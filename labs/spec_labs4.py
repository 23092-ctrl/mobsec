#!/usr/bin/env python3
"""Specialization completion batch 4, part 1: mobile application security testing and network
security testing. Analysis on static or synthetic material only:

  mobile:  decoded files of fictional test apps (manifest, network security config, decompiled
           source, a HAR-style traffic export, API logs). Nothing is installed or run.
  network: synthetic firewall rules, flow logs, scan output and session summaries of a fictional
           network. Nothing is scanned or contacted.

Professional stages end with a remediation the learner makes in local files, re-tested by a
checker that prints a code derived from the evaluation (salted with the lab id).

    python3 labs/spec_labs4.py && python3 labs/cases.py
"""
import gzip
import hashlib
import ipaddress
import json
import os
import random
import shutil
import tarfile

import evolution_labs as ev
import mixed_labs as mx
import soc_labs as soc

IDS = ("mb-01", "mb-02", "mb-03", "mb-04", "nw-01", "nw-02")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


def code_for(lab_id, results):
    """What a checker prints when every check passes (results = list of booleans)."""
    return hashlib.sha256(f"{lab_id}:{json.dumps(results)}".encode()).hexdigest()[:12]


FORM_CHECK = r'''#!/usr/bin/env python3
"""Checks the form of a deliverable: each named section present and filled (20+ characters)."""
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


def manifest(package, perms, components, extra_app=""):
    p = "\n".join(f'    <uses-permission android:name="android.permission.{x}"/>' for x in perms)
    return (f'<?xml version="1.0" encoding="utf-8"?>\n<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="{package}">\n{p}\n'
            f'    <application android:label="{package.split(".")[-1]}"{extra_app}>\n{components}\n    </application>\n</manifest>\n')


# -------------------------------------------------------------------------- mobile ----

def read_manifest():
    comps = ('        <activity android:name=".MainActivity" android:exported="true">\n'
             '            <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>\n'
             '        </activity>\n        <activity android:name=".SettingsActivity" android:exported="false"/>\n'
             '        <receiver android:name=".BootReceiver" android:exported="false">\n'
             '            <intent-filter><action android:name="android.intent.action.BOOT_COMPLETED"/></intent-filter>\n        </receiver>')
    ev.write("mb-01", "torchlight/AndroidManifest.xml", manifest("com.example.torchlight", ["CAMERA", "READ_SMS", "ACCESS_FINE_LOCATION", "RECEIVE_BOOT_COMPLETED"], comps))
    ev.write("mb-01", "store_listing.txt", "Torchlight (fictional test app): turns the camera flash into a torch. Optional: start on boot.\n")
    ev.write("mb-01", "permissions.txt", "CAMERA                  camera and flash\nREAD_SMS                read text messages (dangerous)\n"
                                         "ACCESS_FINE_LOCATION    precise location (dangerous)\nRECEIVE_BOOT_COMPLETED  start after the phone boots\n")
    ev.write("mb-01", "README.txt", "The decoded manifest of a fictional test app. Which requested permissions does the app's purpose not justify?\n"
                                    "Flag: MOBSEC{<permission names, sorted alphabetically, joined by ->}.\n")
    ev.lab(id="mb-01", title=T("Read the manifest", "Lire le manifeste"), mode="guided", level=2, skills=["mobile"], tools=[], minutes=10,
           domain="mobile", env="files", concepts=["android_manifest", "permissions", "components", "least_privilege"],
           objective=T("Read an Android manifest: its permissions and components, and judge them against what the app is for.",
                       "Lis un manifeste Android : ses permissions et composants, et juge-les face à la fonction de l'app."),
           steps=T(["cd /root/labs/mb-01/files && cat store_listing.txt", "grep uses-permission torchlight/AndroidManifest.xml", "cat permissions.txt: what does each one allow?",
                    "Keep the permissions the listing does not explain; sort them, join with -"],
                   ["cd /root/labs/mb-01/files && cat store_listing.txt", "grep uses-permission torchlight/AndroidManifest.xml", "cat permissions.txt : que permet chacune ?",
                    "Garde les permissions que la fiche n'explique pas ; trie-les, joins avec -"]),
           hints=T(["The manifest declares what the app asks for; the store listing says what it is for.", "The camera gives the flash; the boot permission is explained as optional.",
                    "Two dangerous permissions have nothing to do with a torch."],
                   ["Le manifeste déclare ce que l'app demande ; la fiche dit à quoi elle sert.", "La caméra donne le flash ; le démarrage au boot est expliqué comme option.",
                    "Deux permissions dangereuses n'ont rien à voir avec une lampe."]),
           solution=T("A torch needs the camera flash (CAMERA) and optionally starting on boot (RECEIVE_BOOT_COMPLETED), both explained. READ_SMS and ACCESS_FINE_LOCATION are dangerous permissions with no relation to the app's purpose: reading messages could capture one-time codes, precise location tracks the user. Over-requested permissions are a classic finding in a mobile review (and a privacy issue even without malice). Components: only MainActivity is exported, as a launcher must be.",
                      "Une lampe a besoin du flash (CAMERA) et éventuellement de démarrer au boot (RECEIVE_BOOT_COMPLETED), tous deux expliqués. READ_SMS et ACCESS_FINE_LOCATION sont des permissions dangereuses sans lien avec la fonction : lire les SMS peut capter des codes à usage unique, la localisation précise suit l'utilisateur. Les permissions excessives sont un constat classique d'une revue mobile. Composants : seule MainActivity est exportée, comme un lanceur doit l'être."),
           flag="MOBSEC{ACCESS_FINE_LOCATION-READ_SMS}")


def cleartext_config():
    ev.write("mb-02", "app/res/xml/network_security_config.xml",
             '<?xml version="1.0" encoding="utf-8"?>\n<network-security-config>\n'
             '    <base-config cleartextTrafficPermitted="false"/>\n'
             '    <domain-config cleartextTrafficPermitted="true">\n        <domain includeSubdomains="true">legacy-sync.example.invalid</domain>\n    </domain-config>\n'
             '    <domain-config>\n        <domain includeSubdomains="true">api.example.invalid</domain>\n    </domain-config>\n'
             '    <debug-overrides><trust-anchors><certificates src="user"/></trust-anchors></debug-overrides>\n</network-security-config>\n')
    ev.write("mb-02", "app/AndroidManifest.xml", manifest("com.example.notes", ["INTERNET"], '        <activity android:name=".MainActivity" android:exported="true"/>',
                                                          ' android:networkSecurityConfig="@xml/network_security_config"'))
    ev.write("mb-02", "app/endpoints.txt", "https://api.example.invalid/v2/notes\nhttp://legacy-sync.example.invalid/upload (notes backup, includes the session token)\n")
    ev.write("mb-02", "README.txt", "Decoded files of a fictional notes app. Which host may the app reach without encryption, while sending sensitive data?\n"
                                    "Flag: MOBSEC{<host name>}.\n")
    ev.lab(id="mb-02", title=T("Allowed in clear", "Autorisé en clair"), mode="guided", level=3, skills=["mobile", "networking"], tools=[], minutes=10,
           domain="mobile", env="files", concepts=["network_security_config", "cleartext_traffic", "debug_overrides"],
           objective=T("Read an app's network security configuration and find where it allows unencrypted traffic.",
                       "Lis la configuration de sécurité réseau d'une app et trouve où elle autorise du trafic non chiffré."),
           steps=T(["cat app/AndroidManifest.xml: which file configures network security?", "cat app/res/xml/network_security_config.xml", "Default: cleartext allowed or not? Which domain overrides it?",
                    "cat app/endpoints.txt: what goes to that domain?"],
                   ["cat app/AndroidManifest.xml : quel fichier configure la sécurité réseau ?", "cat app/res/xml/network_security_config.xml", "Par défaut : clair autorisé ou non ? Quel domaine change cela ?",
                    "cat app/endpoints.txt : qu'est-ce qui part vers ce domaine ?"]),
           hints=T(["base-config is the default; domain-config entries override it for specific hosts.", "Look for cleartextTrafficPermitted=\"true\".", "debug-overrides only apply to debug builds."],
                   ["base-config est le défaut ; les domain-config le changent pour des hôtes précis.", "Cherche cleartextTrafficPermitted=\"true\".", "debug-overrides ne s'applique qu'aux builds de débogage."]),
           solution=T("The base configuration forbids cleartext, but a domain-config re-allows it for legacy-sync.example.invalid (and its subdomains), and endpoints.txt shows the notes backup, including the session token, goes there over http: anyone on the same Wi-Fi can read or change it. The debug-overrides block trusting user certificates applies only to debug builds (fine for testing, a finding if it ever ships in release). Fix: move the backup to HTTPS and remove the exception.",
                      "La configuration de base interdit le clair, mais un domain-config le réautorise pour legacy-sync.example.invalid (et ses sous-domaines), et endpoints.txt montre que la sauvegarde des notes, jeton de session compris, y part en http : n'importe qui sur le même Wi-Fi peut la lire ou la modifier. Le bloc debug-overrides ne s'applique qu'aux builds de débogage. Correction : passer la sauvegarde en HTTPS et supprimer l'exception."),
           flag="MOBSEC{legacy-sync.example.invalid}")


def api_trust():
    ev.write("mb-03", "decompiled/com/example/shop/ApiClient.java", """package com.example.shop;
// Decompiled (synthetic). Every request carries the same app key; user requests also send the session.
public class ApiClient {
    private static final String APP_KEY = "ak_live_shopapp_7731";   // identical in every installed copy
    private static final String BASE = "https://api.shop.example.invalid";
    Response getOrders(String session) { return get("/v1/orders", session); }
    Response getProfile(String session) { return get("/v1/profile", session); }
    Response exportAll() { return get("/v1/admin/export", null); }      // not reachable from the UI
    private Response get(String path, String session) {
        Request r = new Request(BASE + path).header("X-App-Key", APP_KEY);
        if (session != null) r.header("Authorization", "Bearer " + session);
        return http.send(r);
    }
}
""")
    har = {"log": {"entries": [
        {"request": {"method": "GET", "url": "https://api.shop.example.invalid/v1/orders", "headers": [{"name": "X-App-Key", "value": "ak_live_shopapp_7731"}, {"name": "Authorization", "value": "Bearer s-91f"}]}, "response": {"status": 200}},
        {"request": {"method": "GET", "url": "https://api.shop.example.invalid/v1/profile", "headers": [{"name": "X-App-Key", "value": "ak_live_shopapp_7731"}, {"name": "Authorization", "value": "Bearer s-91f"}]}, "response": {"status": 200}},
        {"request": {"method": "GET", "url": "https://api.shop.example.invalid/v1/orders", "headers": [{"name": "X-App-Key", "value": "ak_live_shopapp_7731"}]}, "response": {"status": 401}}]}}
    ev.write("mb-03", "traffic.har", json.dumps(har, indent=1))
    ev.write("mb-03", "api_access.log", "GET /v1/orders key=ak_live_shopapp_7731 session=none -> 401\nGET /v1/profile key=ak_live_shopapp_7731 session=none -> 401\n"
                                        "GET /v1/admin/export key=ak_live_shopapp_7731 session=none -> 200 (4.1 MB)\n")
    ev.write("mb-03", "README.txt", "A fictional shop app's decompiled client, a traffic export from the test device, and the test API's access log.\n"
                                    "Which endpoint answers with only the key built into the app, without any user session? Flag: MOBSEC{<path>}.\n")
    ev.lab(id="mb-03", title=T("What the API trusts", "Ce que l'API croit"), mode="semi-guided", level=5, skills=["mobile", "web"], tools=["jq"], minutes=20,
           domain="mobile", env="files", concepts=["hardcoded_keys", "api_authorization", "client_vs_server_trust", "har"],
           objective=T("Combine decompiled code, captured traffic and server logs to find an API endpoint that trusts the app instead of the user.",
                       "Combine code décompilé, trafic capturé et journaux serveur pour trouver un point d'API qui fait confiance à l'app plutôt qu'à l'utilisateur."),
           steps=T(["Read ApiClient.java: which headers prove what?", "jq '.log.entries[] | {url: .request.url, status: .response.status}' traffic.har", "Which request in api_access.log succeeds with no session?"],
                   ["Lis ApiClient.java : quels en-têtes prouvent quoi ?", "jq '.log.entries[] | {url: .request.url, status: .response.status}' traffic.har", "Quelle requête de api_access.log réussit sans session ?"]),
           hints=T(["An app key is the same in every copy of the app: anyone who unpacks the app has it.", "User endpoints reject requests without a session (401).", "One method in the client is never called by the UI."],
                   ["Une clé d'app est la même dans chaque copie : quiconque décompresse l'app l'a.", "Les points utilisateurs refusent les requêtes sans session (401).", "Une méthode du client n'est jamais appelée par l'interface."]),
           solution=T("ApiClient sends X-App-Key (a constant in every installed copy) on all requests and a Bearer session only for user calls. The traffic and the access log show /v1/orders and /v1/profile return 401 without a session, so they check the user. /v1/admin/export returns 200 with only the app key: the server treats 'request from our app' as authorisation, and anyone who extracts the key can export everything. A key embedded in an app identifies the app at best; it never authenticates a user. Fix: require an admin session and role server-side, remove the admin call from the client, rotate the key.",
                      "ApiClient envoie X-App-Key (une constante dans chaque copie) sur toutes les requêtes et une session Bearer pour les appels utilisateur. Le trafic et le journal montrent que /v1/orders et /v1/profile renvoient 401 sans session : ils vérifient l'utilisateur. /v1/admin/export renvoie 200 avec la seule clé d'app : le serveur prend « requête venant de notre app » pour une autorisation, et quiconque extrait la clé exporte tout. Une clé embarquée identifie au mieux l'app ; elle n'authentifie jamais un utilisateur. Correction : exiger une session et un rôle admin côté serveur, retirer l'appel du client, changer la clé."),
           flag="MOBSEC{/v1/admin/export}")


def mobile_assessment():
    v13 = ('        <activity android:name=".MainActivity" android:exported="true"/>\n'
           '        <provider android:name=".NotesProvider" android:authorities="com.example.notesplus.provider" android:exported="true"/>')
    v14 = ('        <activity android:name=".MainActivity" android:exported="true"/>\n'
           '        <provider android:name=".NotesProvider" android:authorities="com.example.notesplus.provider" android:exported="false"/>')
    nsc13 = ('<network-security-config>\n    <base-config cleartextTrafficPermitted="false"/>\n'
             '    <domain-config cleartextTrafficPermitted="true"><domain>sync.notesplus.example.invalid</domain></domain-config>\n</network-security-config>\n')
    nsc14 = '<network-security-config>\n    <base-config cleartextTrafficPermitted="false"/>\n</network-security-config>\n'
    build = 'package com.example.notesplus;\npublic final class BuildConfig {\n    public static final String VERSION = "%s";\n    public static final String SYNC_API_SECRET = "sk_sync_4f1e";\n}\n'
    for v, comps, nsc in (("v1.3", v13, nsc13), ("v1.4", v14, nsc14)):
        ev.write("mb-04", f"app_{v}/AndroidManifest.xml", manifest("com.example.notesplus", ["INTERNET"], comps, ' android:networkSecurityConfig="@xml/network_security_config"'))
        ev.write("mb-04", f"app_{v}/res/xml/network_security_config.xml", nsc)
        ev.write("mb-04", f"app_{v}/decompiled/com/example/notesplus/BuildConfig.java", build % v)
    ev.write("mb-04", "evidence/device_log.txt", "12-14 10:02:11 NotesProvider: query content://com.example.notesplus.provider/notes from uid 10231 (com.example.otherapp)\n"
                                                 "12-14 10:02:11 NotesProvider: returned 37 rows\n12-14 10:05:40 SyncClient: POST http://sync.notesplus.example.invalid/upload 200\n")
    ev.write("mb-04", "evidence/scope.md", "Authorised assessment of NotesPlus (fictional), versions 1.3 and 1.4, on a test device and the vendor's test API only.\n")
    ev.write("mb-04", "findings_report.md", template("Mobile assessment report", [("Scope and method", "what was tested, how, with which versions"),
                                                                                ("Findings", "each finding: title, evidence (file and line or log), severity and why"),
                                                                                ("Remediation", "what to change for each finding"),
                                                                                ("Retest of version 1.4", "for each finding: fixed or not, with the evidence"),
                                                                                ("Residual risk", "what remains and what to do next")]))
    ev.write("mb-04", "form_check.py", FORM_CHECK)
    ev.write("mb-04", "README.txt", "Authorised assessment of a fictional app (decoded files only; nothing is installed). Deliverables: the checkpoints in\n"
                                    "the app; findings_report.md (python3 form_check.py findings_report.md 'Scope and method' Findings Remediation\n"
                                    "'Retest of version 1.4' 'Residual risk'). The flag is MOBSEC{<the name of what version 1.4 still exposes>}.\n")
    ev.lab(id="mb-04", title=T("NotesPlus: assess, then retest", "NotesPlus : évaluer, puis revérifier"), mode="unguided", level=7, skills=["mobile", "networking", "web"], tools=["jq"],
           minutes=45, domain="mobile", env="files", mixed=True, simulation=True,
           concepts=["exported_provider", "cleartext_traffic", "embedded_secret", "severity", "retest"],
           objective=T("Assess an app version from static files and device evidence, report findings with severity and fixes, and retest the vendor's new version.",
                       "Évalue une version d'app à partir de fichiers statiques et de preuves de l'appareil, rédige les constats avec gravité et corrections, et revérifie la nouvelle version."),
           steps={}, hints=T(["Look at what other apps can reach, what travels unprotected, and what is shipped inside the app.",
                              "The device log shows one of the findings being used by another app.", "Compare each finding between the two versions, file by file."],
                             ["Regarde ce que les autres apps peuvent atteindre, ce qui circule sans protection, et ce qui est livré dans l'app.",
                              "Le journal de l'appareil montre un des constats utilisé par une autre app.", "Compare chaque constat entre les deux versions, fichier par fichier."]),
           solution=T("Version 1.3 has three findings: the NotesProvider is exported with no permission, and the device log shows another app reading 37 notes through it (high); the network security config allows cleartext to sync.notesplus.example.invalid and uploads go over http (high on shared networks); BuildConfig ships SYNC_API_SECRET, identical in every copy (medium to high depending on what it unlocks). Version 1.4 un-exports the provider and removes the cleartext exception, but SYNC_API_SECRET is still in BuildConfig: that finding stays open. Report each with evidence, severity reasoning and a fix (server-side tokens instead of an embedded secret), and say what the retest proved.",
                      "La version 1.3 a trois constats : NotesProvider est exporté sans permission, et le journal montre une autre app y lire 37 notes (élevé) ; la configuration réseau autorise le clair vers sync.notesplus.example.invalid et les envois partent en http (élevé sur réseau partagé) ; BuildConfig embarque SYNC_API_SECRET, identique dans chaque copie (moyen à élevé selon ce qu'il ouvre). La 1.4 n'exporte plus le fournisseur et retire l'exception, mais SYNC_API_SECRET est toujours dans BuildConfig : ce constat reste ouvert."),
           flag="MOBSEC{SYNC_API_SECRET}",
           stages=[mx.stage("reach", "What can other apps on the device query? (its authority)", "Qu'est-ce que les autres apps peuvent interroger ? (son autorité)", ["com.example.notesplus.provider"]),
                   mx.stage("clear", "Which host receives data without encryption in 1.3?", "Quel hôte reçoit des données en clair en 1.3 ?", ["sync.notesplus.example.invalid"]),
                   mx.stage("fixed", "How many of the three 1.3 findings does 1.4 fix?", "Combien des trois constats de 1.3 la 1.4 corrige-t-elle ?", ["2", "two", "deux"])])


# ------------------------------------------------------------------------- network ----

def segmentation():
    rules = ["# zone policy: dmz (10.10.1.0/24) -> app (10.10.2.0/24) tcp 8443 only; app -> db (10.10.3.0/24) tcp 5432; nothing else crosses zones",
             "-A FORWARD -m state --state ESTABLISHED,RELATED -j ACCEPT",
             "-A FORWARD -s 10.10.1.0/24 -d 10.10.2.0/24 -p tcp --dport 8443 -j ACCEPT",
             "-A FORWARD -s 10.10.2.0/24 -d 10.10.3.0/24 -p tcp --dport 5432 -j ACCEPT",
             "-A FORWARD -s 10.10.9.0/24 -d 10.10.0.0/16 -p tcp --dport 22 -m comment --comment admin-jump -j ACCEPT",
             "-A FORWARD -s 10.10.1.0/24 -d 10.10.0.0/16 -m comment --comment tmp-migration -j ACCEPT",
             "-A FORWARD -j DROP"]
    ev.write("nw-01", "firewall.rules", "\n".join(rules) + "\n")
    r = random.Random(801)
    flows = []
    for _ in range(60):
        flows.append(("10.10.1.%d" % r.randint(10, 20), "10.10.2.%d" % r.randint(10, 20), 8443))
    for _ in range(40):
        flows.append(("10.10.2.%d" % r.randint(10, 20), "10.10.3.5", 5432))
    for _ in range(6):
        flows.append(("10.10.9.4", "10.10.%d.%d" % (r.randint(1, 3), r.randint(5, 20)), 22))
    flows += [("10.10.1.15", "10.10.3.5", 5432)] * 3
    r.shuffle(flows)
    ev.write("nw-01", "flows.csv", "src,dst,dport,action\n" + "".join(f"{a},{b},{p},accept\n" for a, b, p in flows))
    ev.write("nw-01", "zones.txt", "10.10.1.0/24  dmz (public web servers)\n10.10.2.0/24  app\n10.10.3.0/24  db (customer database 10.10.3.5)\n10.10.9.0/24  admin jump hosts\n")
    ev.write("nw-01", "README.txt", "A synthetic firewall ruleset, the intended zone policy (first line) and one day of accepted flows. One flow should never\n"
                                    "happen. Which rule lets it through? Flag: MOBSEC{<the rule's comment>}.\n")
    ev.lab(id="nw-01", title=T("The flow that should not exist", "Le flux qui ne devrait pas exister"), mode="unguided", level=6, skills=["networking"], tools=[], minutes=20,
           domain="network", env="synthetic", concepts=["segmentation", "firewall_rule_order", "flow_logs", "temporary_rules"],
           objective=T("Compare a segmentation policy, a ruleset and observed flows to find a crossing that should not exist and the rule that allows it.",
                       "Compare une politique de segmentation, des règles et des flux observés pour trouver un passage interdit et la règle qui l'autorise."),
           steps={}, hints=T(["Turn the policy line into a list of allowed zone pairs and ports.", "Classify each observed flow by zone: which pair is not on your list?",
                              "Rules apply top to bottom; find the first one that matches that flow."],
                             ["Transforme la ligne de politique en liste de paires de zones et ports autorisés.", "Classe chaque flux observé par zone : quelle paire n'est pas dans ta liste ?",
                              "Les règles s'appliquent de haut en bas ; trouve la première qui correspond à ce flux."]),
           solution=T("The policy allows dmz→app on 8443, app→db on 5432 and admin SSH from the jump hosts. flows.csv shows 10.10.1.15 (a dmz web server) reaching the customer database 10.10.3.5 on 5432: a dmz→db crossing the policy forbids. The first matching rule is '-s 10.10.1.0/24 -d 10.10.0.0/16 ... tmp-migration -j ACCEPT', a broad temporary rule left after a migration. If a web server is compromised, the database is one hop away. Fix: delete the rule, add an expiry process for temporary rules, alert on dmz→db flows.",
                      "La politique autorise dmz→app en 8443, app→db en 5432 et le SSH d'admin depuis les rebonds. flows.csv montre 10.10.1.15 (un serveur web de la dmz) joindre la base clients 10.10.3.5 en 5432 : un passage dmz→db interdit. La première règle correspondante est « tmp-migration », large et temporaire, oubliée après une migration. Correction : supprimer la règle, prévoir une expiration des règles temporaires, alerter sur les flux dmz→db."),
           flag="MOBSEC{tmp-migration}")


RULE_CHECK = r'''#!/usr/bin/env python3
"""Evaluates fixed.rules (one rule per line: allow|deny <src cidr> <dst cidr> <port|any>; the first
matching rule decides; anything unmatched is denied) against the flows the business needs and the flows that must be
blocked, and prints a code when every check passes."""
import hashlib, ipaddress, json, sys
LAB = "nw-02"
rules = []
for line in open(sys.argv[1] if len(sys.argv) > 1 else "fixed.rules"):
    p = line.split("#")[0].split()
    if len(p) == 4 and p[0] in ("allow", "deny"):
        rules.append((p[0], ipaddress.ip_network(p[1]), ipaddress.ip_network(p[2]), p[3]))
def allowed(src, dst, port):
    for verb, s, d, p in rules:
        if ipaddress.ip_address(src) in s and ipaddress.ip_address(dst) in d and (p == "any" or int(p) == port):
            return verb == "allow"
    return False
checks = [(l.split()[0], l.split()[1], int(l.split()[2]), l.split()[3] == "need") for l in open("checks.txt") if l.strip() and not l.startswith("#")]
results = []
for src, dst, port, want in checks:
    got = allowed(src, dst, port)
    results.append(got == want)
    print(f"{'ok ' if got == want else 'FAIL'}  {src} -> {dst}:{port}  {'allowed' if got else 'denied'} (should be {'allowed' if want else 'denied'})")
if all(results):
    print("verification code:", hashlib.sha256(f"{LAB}:{json.dumps(results)}".encode()).hexdigest()[:12])
else:
    print("not yet")
'''


def network_assessment():
    hosts = [("10.20.0.10", "files", [(445, "smb", "3.1.1"), (22, "ssh", "OpenSSH 9.6")]),
             ("10.20.0.20", "intranet", [(443, "https", "nginx 1.24")]),
             ("10.20.0.30", "switch-mgmt", [(23, "telnet", ""), (443, "https", "embedded")]),
             ("10.20.0.40", "reception-pc", [(3389, "rdp", "")]),
             ("10.20.0.250", "vendor-printer", [(9100, "jetdirect", "")])]
    xml = ['<?xml version="1.0"?>', '<scanresult note="synthetic, produced for the exercise; no network was scanned">']
    for ip, name, ports in hosts:
        xml.append(f'  <host addr="{ip}" name="{name}">')
        xml += [f'    <port number="{p}" service="{s}" version="{v}" state="open"/>' for p, s, v in ports]
        xml.append("  </host>")
    xml.append("</scanresult>")
    ev.write("nw-02", "evidence/scan_results.xml", "\n".join(xml) + "\n")
    ev.write("nw-02", "evidence/scope.md", "Authorised assessment (fictional branch office). In scope: 10.20.0.0/24, except 10.20.0.250 (vendor-managed printer:\n"
                                           "do not test, report observations only). Guest Wi-Fi is 10.30.0.0/24. Rules of engagement: no denial of service.\n")
    ev.write("nw-02", "evidence/sessions.txt", "Session summaries from the authorised capture (synthetic):\n"
                                               "10:02 10.20.0.99 -> 10.20.0.30:23 telnet  'login: admin' 'Password: ********' (sent in clear, readable in the capture)\n"
                                               "10:15 10.30.0.57 -> 10.20.0.40:3389 rdp from guest Wi-Fi, connection accepted\n")
    ev.write("nw-02", "current.rules", "allow 10.20.0.0/24 10.20.0.0/24 any\nallow 10.30.0.0/24 10.20.0.0/24 any   # guest Wi-Fi: 'temporary, for the reception PC'\n"
                                       "allow 10.30.0.0/24 0.0.0.0/0 443\n")
    ev.write("nw-02", "fixed.rules", "allow 10.20.0.0/24 10.20.0.0/24 any\nallow 10.30.0.0/24 10.20.0.0/24 any   # guest Wi-Fi: 'temporary, for the reception PC'\n"
                                     "allow 10.30.0.0/24 0.0.0.0/0 443\n")
    checks = ["# src dst port need|block", "10.20.0.40 10.20.0.10 445 need", "10.20.0.11 10.20.0.20 443 need", "10.30.0.57 8.8.8.8 443 need",
              "10.30.0.57 10.20.0.40 3389 block", "10.30.0.57 10.20.0.10 445 block", "10.30.0.57 10.20.0.30 23 block", "10.30.0.57 10.20.0.20 443 block"]
    ev.write("nw-02", "checks.txt", "\n".join(checks) + "\n")
    ev.write("nw-02", "rule_check.py", RULE_CHECK)
    ev.write("nw-02", "assessment_report.md", template("Network assessment report", [("Scope and method", "what was in scope, what was not, how evidence was gathered"),
                                                                                    ("Findings", "each finding with evidence and risk"), ("Remediation plan", "what to change, in which order"),
                                                                                    ("Verification", "how the fix was checked (rule_check.py output)"), ("Limitations", "what this evidence cannot show")]))
    ev.write("nw-02", "form_check.py", FORM_CHECK)
    results = [True] * (len(checks) - 1)
    flag = "MOBSEC{net_" + code_for("nw-02", results) + "}"
    ev.write("nw-02", "README.txt", "Authorised assessment of a fictional branch office, from synthetic evidence (nothing is scanned). Deliverables:\n"
                                    "1. checkpoints in the app; 2. assessment_report.md (python3 form_check.py assessment_report.md 'Scope and method'\n"
                                    "Findings 'Remediation plan' Verification Limitations); 3. edit fixed.rules so the needed flows work and the guest\n"
                                    "network reaches nothing internal; python3 rule_check.py prints the code: the flag is MOBSEC{net_<code>}.\n")
    ev.lab(id="nw-02", title=T("Branch office assessment", "Évaluation de l'agence"), mode="unguided", level=7, skills=["networking"], tools=["python3"], minutes=45,
           domain="network", env="synthetic", simulation=True, concepts=["scope", "cleartext_management", "guest_segmentation", "remediation_verification"],
           objective=T("Work within a scope, turn synthetic evidence into findings, fix the segmentation and verify the fix.",
                       "Travaille dans un périmètre, transforme des preuves synthétiques en constats, corrige la segmentation et vérifie la correction."),
           steps={}, hints=T(["Read the scope first: one host must not be tested.", "Two findings are visible in the sessions; the rules explain one of them.",
                              "0.0.0.0/0 includes internal addresses too; the first matching rule (allow or deny) decides."],
                             ["Lis d'abord le périmètre : un hôte ne doit pas être testé.", "Deux constats apparaissent dans les sessions ; les règles en expliquent un.",
                              "0.0.0.0/0 inclut aussi les adresses internes ; la première règle qui correspond (allow ou deny) décide."]),
           solution=T("Scope excludes 10.20.0.250: observe, do not test. Findings: the switch management interface 10.20.0.30 accepts telnet and the capture shows an admin login in clear (use SSH/HTTPS, change the password); the guest Wi-Fi reaches the internal network because of a 'temporary' allow-any rule, shown by an accepted RDP session from 10.30.0.57 to the reception PC (high). Fix: remove 'allow 10.30.0.0/24 10.20.0.0/24 any' and put 'deny 10.30.0.0/24 10.20.0.0/24 any' before the guest internet rule (0.0.0.0/0 also covers internal addresses); rule_check.py then passes every needed and blocked flow and prints the code. Limitations: synthetic scan output and session summaries are not a live test; the printer was not assessed.",
                      "Le périmètre exclut 10.20.0.250 : observer, pas tester. Constats : l'interface d'administration du commutateur 10.20.0.30 accepte telnet et la capture montre une connexion admin en clair (passer en SSH/HTTPS, changer le mot de passe) ; le Wi-Fi invité atteint le réseau interne à cause d'une règle « temporaire » tout autorisée, prouvée par une session RDP acceptée de 10.30.0.57 vers le PC d'accueil (élevé). Correction : supprimer cette règle et placer « deny 10.30.0.0/24 10.20.0.0/24 any » avant la règle internet invité (0.0.0.0/0 couvre aussi l'interne) ; rule_check.py valide alors tous les flux et affiche le code."),
           flag=flag,
           stages=[mx.stage("out", "Which address must you not test?", "Quelle adresse ne dois-tu pas tester ?", ["10.20.0.250"]),
                   mx.stage("clear", "Which host's management login travels in clear? (address)", "Sur quel hôte la connexion d'administration passe-t-elle en clair ? (adresse)", ["10.20.0.30"]),
                   mx.stage("guest", "Which internal host did the guest Wi-Fi reach? (address)", "Quel hôte interne le Wi-Fi invité a-t-il atteint ? (adresse)", ["10.20.0.40"])])


def build(ids, funcs):
    for d in ids:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    for f in funcs:
        f()
    cat_path = os.path.join(ev.ASSETS, "labs.json")
    cat = json.load(open(cat_path, encoding="utf-8"))
    labs = [m for m in cat["labs"] if m["id"] not in ids]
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
    print(f"{len(ev.NEW)} labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    build(IDS, [read_manifest, cleartext_config, api_trust, mobile_assessment, segmentation, network_assessment])
