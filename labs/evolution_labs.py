#!/usr/bin/env python3
"""New challenge families (MOBSEC evolution): mobile security, container security, malware
triage, OSINT. Builds only these labs and adds them to app/assets/mobsec/labs.json; the 50
existing archives are left byte-for-byte as shipped (labs/build_labs.py regenerates them with
new timestamps and random zip encryption headers, which would change installed labs for no
reason).

Every lab here is synthetic and static: no network, no real person, nothing executes a
sample. Archives are deterministic (fixed gzip/zip/tar timestamps), so a rebuild gives the same
SHA-256.

    python3 labs/evolution_labs.py
"""
import base64
import gzip
import hashlib
import io
import json
import os
import random
import shutil
import struct
import tarfile
import zipfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "build")
ASSETS = os.path.join(HERE, "..", "app", "assets", "mobsec")
EPOCH = (2026, 1, 1, 0, 0, 0)
NEW = []


def sha(s):
    return hashlib.sha256(s.encode()).hexdigest()


def write(lab, rel, content, mode=0o644):
    p = os.path.join(OUT, lab, "files", rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(content.encode() if isinstance(content, str) else content)
    os.chmod(p, mode)


def zip_bytes(entries):
    """A zip with fixed timestamps (deterministic)."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in entries:
            info = zipfile.ZipInfo(name, date_time=EPOCH)
            info.external_attr = 0o644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, data)
    return buf.getvalue()


def tar_bytes(entries):
    """An uncompressed tar of (name, bytes) with fixed metadata."""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.GNU_FORMAT) as t:
        for name, data in entries:
            info = tarfile.TarInfo(name)
            info.size = len(data)
            info.mtime = 0
            info.mode = 0o644
            info.uname = info.gname = "root"
            t.addfile(info, io.BytesIO(data))
    return buf.getvalue()


def png_with_text(pairs):
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + bytes([90 + y * 10] * 16) for y in range(16))
    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 16, 16, 8, 0, 0, 0, 0))
    for k, v in pairs:
        out += chunk(b"tEXt", k.encode() + b"\x00" + v.encode())
    return out + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def lab(**m):
    m["flag_sha256"] = sha(m.pop("flag"))
    NEW.append(m)


def mobile():
    # mob-01: an exported activity in a decoded APK
    f = "MOBSEC{exported_components_are_doors}"
    manifest = """<?xml version="1.0" encoding="utf-8"?>
<!-- Decoded with apktool (text, not the binary XML inside a real APK) -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.example.shopnotes">
    <uses-permission android:name="android.permission.INTERNET"/>
    <application android:label="@string/app_name" android:allowBackup="true">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <activity android:name=".SettingsActivity" android:exported="false"/>
        <activity android:name=".AdminPanelActivity" android:exported="true">
            <meta-data android:name="panel.unlock" android:value="@string/admin_unlock_code"/>
        </activity>
        <service android:name=".SyncService" android:exported="false"/>
        <receiver android:name=".BootReceiver" android:exported="true" android:permission="android.permission.RECEIVE_BOOT_COMPLETED"/>
    </application>
</manifest>
"""
    rng = random.Random(101)
    strings = ['<?xml version="1.0" encoding="utf-8"?>', "<resources>", '    <string name="app_name">Shop Notes</string>']
    for i in range(40):
        strings.append(f'    <string name="label_{i:02d}">{rng.choice(["Cart", "Item", "Price", "Total", "Search", "Back"])} {i}</string>')
    strings.insert(25, f'    <string name="admin_unlock_code">{f}</string>')
    strings.append("</resources>")
    apk = zip_bytes([("AndroidManifest.xml", manifest), ("res/values/strings.xml", "\n".join(strings) + "\n"),
                     ("classes.dex.txt", "(placeholder: the bytecode is not needed for this exercise)\n"),
                     ("META-INF/MANIFEST.MF", "Manifest-Version: 1.0\n")])
    write("mob-01", "shopnotes-decoded.apk", apk)
    write("mob-01", "README.txt", "A tester decoded this app with apktool and zipped the result.\n"
          "Which component can any other app on the phone open, and what does it unlock?\n")
    lab(id="mob-01", title={"en": "Open doors in the manifest", "fr": "Des portes ouvertes dans le manifeste"}, mode="semi-guided", level=3,
        skills=["mobile"], tools=["unzip"], minutes=12, flag=f,
        domain="mobile", concepts=["android_manifest", "exported_components"],
        objective={"en": "Find the activity any app can open, and the secret it unlocks.",
                   "fr": "Trouve l'activité que n'importe quelle app peut ouvrir, et le secret qu'elle débloque."},
        steps={"en": ["cd /root/labs/mob-01/files && unzip -o shopnotes-decoded.apk -d app",
                      "List the components marked exported: grep -n 'exported=\"true\"' app/AndroidManifest.xml",
                      "One of them is not the launcher: read its meta-data, it points to a string resource",
                      "Look that resource up in app/res/values/strings.xml"],
               "fr": ["cd /root/labs/mob-01/files && unzip -o shopnotes-decoded.apk -d app",
                      "Liste les composants exportés : grep -n 'exported=\"true\"' app/AndroidManifest.xml",
                      "L'un d'eux n'est pas le lanceur : lis sa meta-data, elle renvoie à une ressource texte",
                      "Cherche cette ressource dans app/res/values/strings.xml"]},
        hints={"en": ["An APK is a zip. An exported component can be started by any other app.",
                      "MainActivity must be exported (it is the launcher). Look at the other exported activity.",
                      "Its meta-data value is @string/admin_unlock_code: grep admin_unlock_code app/res/values/strings.xml"],
               "fr": ["Un APK est un zip. Un composant exporté peut être lancé par n'importe quelle autre app.",
                      "MainActivity doit être exportée (c'est le lanceur). Regarde l'autre activité exportée.",
                      "Sa meta-data vaut @string/admin_unlock_code : grep admin_unlock_code app/res/values/strings.xml"]},
        solution={"en": "Unzip the APK, then search the manifest for android:exported=\"true\". MainActivity is exported because it is the launcher, which is normal. AdminPanelActivity is also exported and has no permission, so any app could open the admin panel. Its meta-data names the string resource admin_unlock_code, whose value in res/values/strings.xml is the flag. Fix: android:exported=\"false\", or require a signature permission.",
                  "fr": "Décompresse l'APK, puis cherche android:exported=\"true\" dans le manifeste. MainActivity est exportée parce que c'est le lanceur : c'est normal. AdminPanelActivity est aussi exportée, sans permission : n'importe quelle app peut ouvrir le panneau d'administration. Sa meta-data désigne la ressource admin_unlock_code, dont la valeur dans res/values/strings.xml est le drapeau. Correction : android:exported=\"false\", ou une permission de signature."})

    # mob-02: secrets stored in plain shared preferences
    f = "MOBSEC{shared_prefs_are_not_a_vault}"
    token = base64.b64encode(json.dumps({"user": "demo", "role": "admin", "backup_code": f}).encode()).decode()
    base = "data/data/com.example.notes"
    write("mob-02", f"{base}/shared_prefs/settings.xml", f"""<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <boolean name="dark_mode" value="true" />
    <string name="language">fr</string>
    <int name="launch_count" value="42" />
</map>
""")
    write("mob-02", f"{base}/shared_prefs/session.xml", f"""<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="last_screen">notes_list</string>
    <string name="auth_blob">{token}</string>
    <long name="expires" value="1798761600000" />
</map>
""")
    write("mob-02", f"{base}/files/notes/0001.txt", "Buy bread\n")
    write("mob-02", f"{base}/files/notes/0002.txt", "Call the bank on Monday\n")
    write("mob-02", f"{base}/cache/img_7f2.tmp", bytes(random.Random(7).randrange(256) for _ in range(512)))
    write("mob-02", "README.txt", "A rooted test phone gave us this copy of an app's private folder.\n"
          "The developers say \"everything sensitive is encoded\". Check that claim.\n")
    lab(id="mob-02", title={"en": "Encoded is not encrypted", "fr": "Encodé n'est pas chiffré"}, mode="unguided", level=5,
        skills=["mobile", "crypto"], tools=[], minutes=15, flag=f,
        domain="mobile", concepts=["insecure_storage", "encoding_vs_encryption"],
        objective={"en": "Find what the app stores about its user and recover the backup code.",
                   "fr": "Trouve ce que l'app stocke sur son utilisateur et récupère le code de secours."},
        steps={}, hints={"en": ["Android apps keep settings in shared_prefs/*.xml, readable by anyone with the folder.",
                                "One value looks random but only uses letters, digits, + and /, and ends like base64.",
                                "Decode it: echo VALUE | base64 -d"],
                         "fr": ["Les apps Android gardent leurs réglages dans shared_prefs/*.xml, lisibles par qui a le dossier.",
                                "Une valeur semble aléatoire mais n'utilise que des lettres, chiffres, + et / : du base64.",
                                "Décode-la : echo VALEUR | base64 -d"]},
        solution={"en": "List data/data/com.example.notes/shared_prefs: session.xml has an auth_blob value. It is base64, an encoding anyone can reverse, not encryption. base64 -d gives a JSON object with role admin and the backup_code, which is the flag. Fix: store secrets with Android Keystore-backed encryption (EncryptedSharedPreferences) and do not keep long-lived tokens at all if possible.",
                  "fr": "Liste data/data/com.example.notes/shared_prefs : session.xml contient une valeur auth_blob. C'est du base64, un encodage que tout le monde peut inverser, pas du chiffrement. base64 -d donne un objet JSON avec le rôle admin et le backup_code, qui est le drapeau. Correction : chiffrer les secrets avec le Keystore Android (EncryptedSharedPreferences), et éviter de garder des jetons longue durée."})


def containers():
    # cont-01: a secret deleted in a later layer is still in the image
    f = "MOBSEC{deleted_is_not_gone}"
    l1 = tar_bytes([("app/app.py", b"print('hello from the app')\n"), ("app/requirements.txt", b"flask==3.0.0\n")])
    l2 = tar_bytes([("app/.env", f"DATABASE_URL=postgres://app@db/app\nAPI_KEY={f}\n".encode())])
    l3 = tar_bytes([("app/.wh..env", b""), ("app/config.yaml", b"debug: false\n")])
    ids = [hashlib.sha256(l).hexdigest() for l in (l1, l2, l3)]
    config = {"architecture": "amd64", "os": "linux", "config": {"Cmd": ["python3", "/app/app.py"]},
              "history": [{"created_by": "COPY app/ /app/"}, {"created_by": "COPY .env /app/.env"},
                          {"created_by": "RUN rm /app/.env  # remove the secret before publishing"}]}
    cfg = json.dumps(config, indent=1).encode()
    cfg_id = hashlib.sha256(cfg).hexdigest()
    manifest = json.dumps([{"Config": f"{cfg_id}.json", "RepoTags": ["shopapp:1.2"], "Layers": [f"{i}/layer.tar" for i in ids]}], indent=1).encode()
    image = tar_bytes([("manifest.json", manifest), (f"{cfg_id}.json", cfg)] + [(f"{i}/layer.tar", l) for i, l in zip(ids, (l1, l2, l3))])
    write("cont-01", "shopapp-1.2.tar", image)
    write("cont-01", "README.txt", "This is `docker save shopapp:1.2`. The Dockerfile removes the .env file\n"
          "before the image is published, so the team says the API key is safe.\n")
    lab(id="cont-01", title={"en": "Deleted is not gone", "fr": "Supprimé n'est pas effacé"}, mode="semi-guided", level=4,
        skills=["containers"], tools=["jq"], minutes=15, flag=f,
        domain="containers", concepts=["image_layers", "secrets_in_images"],
        objective={"en": "Recover the API key that the last layer \"removed\" from the image.",
                   "fr": "Récupère la clé d'API que la dernière couche a « supprimée » de l'image."},
        steps={"en": ["cd /root/labs/cont-01/files && mkdir -p img && tar xf shopapp-1.2.tar -C img",
                      "Read the layer order: jq . img/manifest.json, and the history in the config file",
                      "List each layer: for l in img/*/layer.tar; do echo $l; tar tf $l; done",
                      "A file named .wh.<name> deletes <name> in later layers: the earlier layer still holds it"],
               "fr": ["cd /root/labs/cont-01/files && mkdir -p img && tar xf shopapp-1.2.tar -C img",
                      "Lis l'ordre des couches : jq . img/manifest.json, et l'historique dans le fichier de config",
                      "Liste chaque couche : for l in img/*/layer.tar; do echo $l; tar tf $l; done",
                      "Un fichier .wh.<nom> supprime <nom> dans les couches suivantes : la couche d'avant le contient encore"]},
        hints={"en": ["An image is a stack of tar layers; each layer only adds or masks files.",
                      "The history says the .env file was copied in one layer and removed in the next one.",
                      "Extract app/.env from the layer that added it: tar xOf img/<layer>/layer.tar app/.env"],
               "fr": ["Une image est une pile de couches tar ; chaque couche ajoute ou masque des fichiers.",
                      "L'historique dit que .env a été copié dans une couche et supprimé dans la suivante.",
                      "Extrais app/.env de la couche qui l'a ajouté : tar xOf img/<couche>/layer.tar app/.env"]},
        solution={"en": "Extract the saved image: manifest.json lists three layers. The config history shows COPY .env in the second layer and RUN rm in the third. The third layer only contains a whiteout file app/.wh..env, which hides .env in the running container, but the second layer still contains app/.env with API_KEY, the flag. Anyone who can pull the image can read it. Fix: never COPY secrets into an image; pass them at run time (secrets, environment) or use multi-stage builds.",
                  "fr": "Extrais l'image : manifest.json liste trois couches. L'historique de la config montre COPY .env dans la deuxième couche et RUN rm dans la troisième. La troisième ne contient qu'un fichier de masquage app/.wh..env, qui cache .env dans le conteneur, mais la deuxième contient toujours app/.env avec API_KEY, le drapeau. Quiconque peut télécharger l'image peut le lire. Correction : ne jamais COPY de secrets dans une image ; les fournir à l'exécution (secrets, variables) ou utiliser un build multi-étapes."})

    # cont-02: the dangerous service in a compose file
    f = "MOBSEC{metrics_SYS_ADMIN}"
    compose = """# Production stack (review before deploying)
services:
  web:
    image: shop/web:2.1
    ports: ["443:8443"]
    read_only: true
    user: "1000:1000"
    cap_drop: [ALL]
  worker:
    image: shop/worker:2.1
    user: "1000:1000"
    environment:
      QUEUE_URL: redis://cache:6379
  cache:
    image: redis:7
    command: ["redis-server", "--protected-mode", "yes"]
  metrics:
    image: shop/metrics:0.9
    privileged: true
    cap_add: [SYS_ADMIN]
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /:/host:ro
  backup:
    image: shop/backup:1.0
    user: "1000:1000"
    volumes:
      - ./backups:/backups
"""
    write("cont-02", "docker-compose.yml", compose)
    write("cont-02", "README.txt", "Review this compose file. One service can take over the whole host.\n"
          "The flag is MOBSEC{<service name>_<the capability it adds>}.\n")
    lab(id="cont-02", title={"en": "Who can escape?", "fr": "Qui peut s'échapper ?"}, mode="unguided", level=5,
        skills=["containers", "privesc"], tools=[], minutes=10, flag=f,
        domain="containers", concepts=["container_isolation", "linux_capabilities"],
        objective={"en": "Find the service that breaks container isolation and the capability it adds.",
                   "fr": "Trouve le service qui casse l'isolation des conteneurs et la capacité qu'il ajoute."},
        steps={}, hints={"en": ["Isolation breaks with privileged mode, extra capabilities, or the Docker socket mounted inside.",
                                "grep -n -E 'privileged|cap_add|docker.sock' docker-compose.yml",
                                "One service has all three; the flag uses its name and the capability in cap_add."],
                         "fr": ["L'isolation casse avec le mode privilégié, des capacités en plus, ou le socket Docker monté dedans.",
                                "grep -n -E 'privileged|cap_add|docker.sock' docker-compose.yml",
                                "Un service a les trois ; le drapeau utilise son nom et la capacité de cap_add."]},
        solution={"en": "Search the file for privileged, cap_add and docker.sock. Only metrics has them: privileged: true disables most isolation, cap_add SYS_ADMIN grants mount and many admin operations, and mounting /var/run/docker.sock lets it start new privileged containers on the host. Read-only access to / also exposes host files. The flag is MOBSEC{metrics_SYS_ADMIN}. Fix: no privileged mode, drop all capabilities and add back only what is needed, never mount the Docker socket into an app container.",
                  "fr": "Cherche privileged, cap_add et docker.sock dans le fichier. Seul metrics les a : privileged: true désactive l'essentiel de l'isolation, cap_add SYS_ADMIN donne le montage et beaucoup d'opérations d'administration, et monter /var/run/docker.sock lui permet de lancer de nouveaux conteneurs privilégiés sur l'hôte. L'accès en lecture à / expose aussi les fichiers de l'hôte. Le drapeau est MOBSEC{metrics_SYS_ADMIN}. Correction : pas de mode privilégié, retirer toutes les capacités et n'ajouter que le nécessaire, ne jamais monter le socket Docker dans un conteneur applicatif."})


def malware():
    # mal-01: an obfuscated dropper script, analysed without running it
    f = "MOBSEC{update-c2.example.invalid}"
    payload = ("#!/bin/sh\n# MOBSEC training sample: inert, it only prints. Never run unknown scripts.\n"
               f"C2=\"{f[7:-1]}\"\n"
               "echo \"would download http://$C2/stage2 (training sample: nothing happens)\"\n")
    stage = base64.b64encode(gzip.compress(payload.encode(), mtime=0)).decode()
    script = ("#!/bin/sh\n# system updater v3 (found in /tmp on a compromised server)\n"
              "sleep 1\n"
              f"P='{stage}'\n"
              "eval \"$(echo \"$P\" | base64 -d | gunzip)\"\n")
    write("mal-01", "update.sh", script, mode=0o644)
    write("mal-01", "README.txt", "update.sh was found on a server. Do NOT run it.\n"
          "Find the command-and-control host it contacts. The flag is MOBSEC{<host>}.\n")
    lab(id="mal-01", title={"en": "Unwrap the dropper", "fr": "Déballe le dropper"}, mode="semi-guided", level=4,
        skills=["malware", "forensics"], tools=[], minutes=12, flag=f,
        domain="malware", concepts=["static_analysis", "deobfuscation", "ioc_extraction"],
        objective={"en": "Without running update.sh, decode what it would execute and find its C2 host.",
                   "fr": "Sans lancer update.sh, décode ce qu'il exécuterait et trouve son hôte C2."},
        steps={"en": ["cd /root/labs/mal-01/files && cat update.sh (read it, never run it)",
                      "The last line evals text that is base64, then gzip",
                      "Decode it yourself into a file: grep \"^P=\" update.sh | cut -d\"'\" -f2 | base64 -d | gunzip > stage2.txt",
                      "Read stage2.txt and find the host"],
               "fr": ["cd /root/labs/mal-01/files && cat update.sh (lis-le, ne le lance jamais)",
                      "La dernière ligne exécute (eval) un texte en base64 puis gzip",
                      "Décode-le toi-même dans un fichier : grep \"^P=\" update.sh | cut -d\"'\" -f2 | base64 -d | gunzip > stage2.txt",
                      "Lis stage2.txt et trouve l'hôte"]},
        hints={"en": ["Never run a sample: read it. eval runs whatever text it is given.",
                      "The text goes through base64 -d then gunzip before eval: do the same, but write to a file instead of eval.",
                      "In the decoded stage, the C2 variable holds the host."],
               "fr": ["Ne lance jamais un échantillon : lis-le. eval exécute le texte qu'on lui donne.",
                      "Le texte passe par base64 -d puis gunzip avant eval : fais pareil, mais écris dans un fichier au lieu d'eval.",
                      "Dans l'étape décodée, la variable C2 contient l'hôte."]},
        solution={"en": "Reading update.sh shows P='...' and eval \"$(echo \"$P\" | base64 -d | gunzip)\". Reproduce the decoding without eval: extract P, base64 -d, gunzip, and save the result. The second stage sets C2=\"update-c2.example.invalid\": that host is the indicator of compromise to block and search for in logs. The flag is MOBSEC{update-c2.example.invalid}. The lesson: static analysis decodes layers by hand; running a sample to see what it does is how infections spread.",
                  "fr": "La lecture de update.sh montre P='...' et eval \"$(echo \"$P\" | base64 -d | gunzip)\". Reproduis le décodage sans eval : extrais P, base64 -d, gunzip, et enregistre le résultat. La deuxième étape fixe C2=\"update-c2.example.invalid\" : cet hôte est l'indicateur de compromission à bloquer et à chercher dans les journaux. Le drapeau est MOBSEC{update-c2.example.invalid}. La leçon : l'analyse statique décode les couches à la main ; lancer un échantillon pour voir ce qu'il fait, c'est ainsi que les infections se propagent."})

    # mal-02: which sample matches a known-bad hash?
    f = "MOBSEC{known_bad_by_its_hash}"
    rng = random.Random(202)
    samples = {}
    for i in range(14):
        name = f"sample_{i:02d}.bin"
        body = f"MOBSEC training sample {i}: harmless bytes\n".encode() + bytes(rng.randrange(256) for _ in range(rng.randint(200, 600)))
        samples[name] = body
    samples["sample_09.bin"] = b"MOBSEC training sample 9: harmless bytes\nmarker: " + f.encode() + b"\n" + bytes(rng.randrange(256) for _ in range(300))
    decoy = b"MOBSEC training sample: invoice.pdf.exe (harmless)\n" + bytes(rng.randrange(256) for _ in range(256))
    samples["invoice.pdf.exe"] = decoy
    for n, b in samples.items():
        write("mal-02", f"quarantine/{n}", b)
    bad = hashlib.sha256(samples["sample_09.bin"]).hexdigest()
    other = [hashlib.sha256(bytes(rng.randrange(256) for _ in range(64))).hexdigest() for _ in range(6)]
    feed = ["# Threat feed (synthetic): SHA-256  family", f"{other[0]}  LockerDemo", f"{other[1]}  StealerDemo",
            f"{bad}  LoaderDemo", f"{other[2]}  MinerDemo", f"{other[3]}  BotDemo",
            "# note: names lie; hashes do not (invoice.pdf.exe is NOT in this feed)"]
    write("mal-02", "iocs.txt", "\n".join(feed) + "\n")
    write("mal-02", "README.txt", "15 files were quarantined. A threat feed lists known-bad SHA-256 hashes.\n"
          "Which file is known-bad? Its content holds the flag.\n")
    lab(id="mal-02", reinstall_if_unmarked=True, title={"en": "Trust the hash, not the name", "fr": "Crois l'empreinte, pas le nom"}, mode="unguided", level=6,
        skills=["malware", "crypto"], tools=[], minutes=12, flag=f,
        domain="malware", concepts=["file_hashes", "ioc_matching"],
        objective={"en": "Match the quarantined files against the threat feed and identify the known-bad one.",
                   "fr": "Compare les fichiers en quarantaine au flux de menaces et identifie le malveillant connu."},
        steps={}, hints={"en": ["A suspicious name (invoice.pdf.exe) proves nothing; a hash identifies exact content.",
                                "Compute every hash: sha256sum quarantine/*",
                                "Keep the files whose hash is in the feed: sha256sum quarantine/* > h.txt; grep -o '^[0-9a-f]\\{64\\}' iocs.txt | grep -F -f - h.txt"],
                         "fr": ["Un nom suspect (invoice.pdf.exe) ne prouve rien ; une empreinte identifie un contenu exact.",
                                "Calcule toutes les empreintes : sha256sum quarantine/*",
                                "Garde les fichiers dont l'empreinte est dans le flux : sha256sum quarantine/* > h.txt; grep -o '^[0-9a-f]\\{64\\}' iocs.txt | grep -F -f - h.txt"]},
        solution={"en": "sha256sum every file in quarantine/ and compare with the hashes in iocs.txt. Only sample_09.bin matches (LoaderDemo); invoice.pdf.exe looks scary but is not in the feed. strings sample_09.bin shows the marker line with the flag. Hash matching finds exact known files; it misses any modified variant, which is why analysts also use behaviour and fuzzy hashes.",
                  "fr": "Calcule sha256sum de chaque fichier de quarantine/ et compare aux empreintes de iocs.txt. Seul sample_09.bin correspond (LoaderDemo) ; invoice.pdf.exe fait peur mais n'est pas dans le flux. strings sample_09.bin montre la ligne marker avec le drapeau. La comparaison d'empreintes trouve les fichiers connus exacts ; elle rate toute variante modifiée, c'est pourquoi les analystes utilisent aussi le comportement et les empreintes floues."})


def osint():
    # osint-01: where was the photo taken? (metadata + an offline gazetteer)
    f = "MOBSEC{Tiris_Oasis}"
    write("osint-01", "post_photo.png", png_with_text([("Software", "PhoneCam 4.2"), ("Creation Time", "2026:03:14 17:42:09"),
                                                       ("GPS", "22.1043 N, 11.8721 W"), ("Comment", "sunset after the trip")]))
    towns = [("name", "lat", "lon")] + [
        ("Ksar_Amane", "21.9730", "-12.0405"), ("Tiris_Oasis", "22.1040", "-11.8725"), ("Dune_Gate", "22.4012", "-11.1033"),
        ("Wadi_Lune", "21.1044", "-11.8720"), ("Port_Saline", "20.8811", "-16.9900"), ("Tiris_North", "22.9043", "-11.8721")]
    write("osint-01", "gazetteer.csv", "\n".join(",".join(r) for r in towns) + "\n")
    write("osint-01", "README.txt", "A (fictional) account posted post_photo.png saying \"I never left the city\".\n"
          "gazetteer.csv lists (fictional) places with their coordinates. Where was the photo taken?\n"
          "The flag is MOBSEC{<place name>}. West longitudes are negative in the gazetteer.\n")
    lab(id="osint-01", title={"en": "The photo talks", "fr": "La photo parle"}, mode="guided", level=2,
        skills=["osint", "forensics"], tools=["exiftool"], minutes=10, flag=f,
        domain="osint", concepts=["metadata", "geolocation", "source_verification"],
        objective={"en": "Use the photo's metadata and the offline gazetteer to find where it was taken.",
                   "fr": "Utilise les métadonnées de la photo et le répertoire hors ligne pour trouver où elle a été prise."},
        steps={"en": ["cd /root/labs/osint-01/files && exiftool post_photo.png (or strings post_photo.png)",
                      "Note the GPS line: 22.1043 N, 11.8721 W means lat 22.1043, lon -11.8721",
                      "Find the closest place in gazetteer.csv: cat gazetteer.csv",
                      "Careful: Tiris_North has the same longitude but not the same latitude"],
               "fr": ["cd /root/labs/osint-01/files && exiftool post_photo.png (ou strings post_photo.png)",
                      "Note la ligne GPS : 22.1043 N, 11.8721 W veut dire lat 22.1043, lon -11.8721",
                      "Trouve le lieu le plus proche dans gazetteer.csv : cat gazetteer.csv",
                      "Attention : Tiris_North a la même longitude mais pas la même latitude"]},
        hints={"en": ["Photos often keep where and when they were taken in their metadata.",
                      "exiftool post_photo.png shows a GPS field. W means a negative longitude.",
                      "Compare both coordinates, not just one: only one place is within 0.001 of both."],
               "fr": ["Les photos gardent souvent où et quand elles ont été prises dans leurs métadonnées.",
                      "exiftool post_photo.png montre un champ GPS. W veut dire une longitude négative.",
                      "Compare les deux coordonnées, pas une seule : un seul lieu est à moins de 0,001 des deux."]},
        solution={"en": "exiftool shows GPS 22.1043 N, 11.8721 W (the creation time too). In the gazetteer, west is negative, so look for lat ≈ 22.104 and lon ≈ -11.872. Tiris_Oasis (22.1040, -11.8725) matches both; Tiris_North and Wadi_Lune match only one coordinate. The flag is MOBSEC{Tiris_Oasis}. The post's claim is contradicted by its own metadata; in a real investigation, metadata can be stripped or forged, so it is evidence to corroborate, not proof.",
                  "fr": "exiftool montre GPS 22.1043 N, 11.8721 W (et l'heure de création). Dans le répertoire, l'ouest est négatif : cherche lat ≈ 22.104 et lon ≈ -11.872. Tiris_Oasis (22.1040, -11.8725) correspond aux deux ; Tiris_North et Wadi_Lune n'en correspondent qu'à une. Le drapeau est MOBSEC{Tiris_Oasis}. L'affirmation du message est contredite par ses propres métadonnées ; dans une vraie enquête, les métadonnées peuvent être effacées ou falsifiées : c'est un indice à recouper, pas une preuve."})

    # osint-02: correlate a (fictional) username across three sources
    f = "MOBSEC{reuse_links_accounts}"
    forum = [{"user": "night_owl_77", "joined": "2024-02-11", "bio": "coffee, CTFs, synthwave", "posts": 312},
             {"user": "night_owl_7", "joined": "2025-09-30", "bio": "birds and photography", "posts": 4},
             {"user": "dawn_runner", "joined": "2023-05-05", "bio": "marathons", "posts": 88}]
    write("osint-02", "forum_profiles.json", json.dumps(forum, indent=1) + "\n")
    commits = ["commit 9a1c  Author: dawn_runner <dawn.runner@example.invalid>  Date: 2025-01-02  fix typo",
               "commit 4f2e  Author: night_owl_77 <n.owl.77@example.invalid>  Date: 2025-03-14  add ctf solver",
               "commit 77b0  Author: night_owl_7 <owl7.birds@example.invalid>  Date: 2025-10-01  first photo gallery",
               "commit c3d9  Author: night_owl_77 <n.owl.77@example.invalid>  Date: 2025-06-20  refactor"]
    write("osint-02", "git_log.txt", "\n".join(commits) + "\n")
    pastes = ["--- paste 1 by owl7.birds@example.invalid\nbird list for the weekend: heron, kestrel\n",
              "--- paste 2 by n.owl.77@example.invalid\nnotes to self: " + f + " (do not share)\n",
              "--- paste 3 by night.owl.77@example.invalid\nselling cheap accounts, contact me (account created yesterday)\n"]
    write("osint-02", "pastes.txt", "\n".join(pastes))
    write("osint-02", "README.txt", "All data here is fictional. Three sources mention people called night owl.\n"
          "Which paste was written by the forum user night_owl_77? Its note is the flag.\n"
          "Beware of look-alike names: link accounts by evidence, not by resemblance.\n")
    lab(id="osint-02", title={"en": "Same person?", "fr": "La même personne ?"}, mode="unguided", level=5,
        skills=["osint"], tools=["jq"], minutes=12, flag=f,
        domain="osint", concepts=["account_correlation", "source_reliability"],
        objective={"en": "Link the forum user night_owl_77 to one paste using evidence across the sources.",
                   "fr": "Relie l'utilisateur night_owl_77 du forum à un message en t'appuyant sur des preuves."},
        steps={}, hints={"en": ["Three look-alike identities: night_owl_77, night_owl_7 and an email night.owl.77.",
                                "The git log ties a username to an email address.",
                                "Follow night_owl_77 → its commit email → the paste signed by that exact email."],
                         "fr": ["Trois identités qui se ressemblent : night_owl_77, night_owl_7 et un e-mail night.owl.77.",
                                "Le journal git relie un nom d'utilisateur à une adresse e-mail.",
                                "Suis night_owl_77 → l'e-mail de ses commits → le message signé par exactement cet e-mail."]},
        solution={"en": "The forum confirms night_owl_77 (active since 2024). In git_log.txt, both commits by night_owl_77 use n.owl.77@example.invalid. In pastes.txt, paste 2 is by that exact address and contains the flag. Paste 3 uses a look-alike address (night.owl.77) created recently and asks for money: a classic impersonation, not the same person. Linking accounts needs a shared identifier, not a similar name.",
                  "fr": "Le forum confirme night_owl_77 (actif depuis 2024). Dans git_log.txt, ses deux commits utilisent n.owl.77@example.invalid. Dans pastes.txt, le message 2 vient exactement de cette adresse et contient le drapeau. Le message 3 utilise une adresse qui ressemble (night.owl.77), créée récemment, et demande de l'argent : une usurpation classique, pas la même personne. Relier des comptes demande un identifiant commun, pas un nom ressemblant."})


def main():
    for d in ("mob-01", "mob-02", "cont-01", "cont-02", "mal-01", "mal-02", "osint-01", "osint-02"):
        shutil.rmtree(os.path.join(OUT, d), ignore_errors=True)
    mobile()
    containers()
    malware()
    osint()
    cat_path = os.path.join(ASSETS, "labs.json")
    cat = json.load(open(cat_path, encoding="utf-8"))
    new_ids = {m["id"] for m in NEW}
    labs = [m for m in cat["labs"] if m["id"] not in new_ids]
    for m in NEW:
        path = os.path.join(ASSETS, "labs", f"{m['id']}.tar.gz")
        with open(path, "wb") as raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as gz, \
                tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as t:
            def clean(info):
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = 0
                return info
            t.add(os.path.join(OUT, m["id"]), arcname=m["id"], filter=clean)
        m["archive"] = f"labs/{m['id']}.tar.gz"
        m["archive_sha256"] = hashlib.sha256(open(path, "rb").read()).hexdigest()
        m["size_kb"] = round(os.path.getsize(path) / 1024, 1)
        labs.append(m)
    labs.sort(key=lambda m: (m["level"], m["id"]))
    with open(cat_path, "w", encoding="utf-8") as fh:
        json.dump({"version": cat.get("version", 1), "labs": labs}, fh, ensure_ascii=False, indent=1)
    print(f"{len(NEW)} new labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
