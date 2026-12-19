#!/usr/bin/env python3
"""Mixed-domain investigations: one realistic scenario, several disciplines, checkpoints that
must be connected. Presented as unguided cases (labs/cases.py hides their classification).

mix-01 "Saturday, 03:12": web log analysis → file signature → static decoding of an inert
script → XOR with the key the script carries. mix-02 "Monday morning": SSH log analysis → a
backup whose name lies about its format → a salted hash cracked from a list.

Synthetic and static, like labs/evolution_labs.py (whose deterministic helpers it reuses):
nothing runs, nothing reaches a network, every name and address is fictional or reserved.

    python3 labs/evolution_labs.py && python3 labs/mixed_labs.py && python3 labs/cases.py
"""
import base64
import gzip
import hashlib
import io
import json
import os
import random
import shutil
import tarfile

import evolution_labs as ev

IDS = ("mix-01", "mix-02")


def norm_sha(answer):
    """Checkpoint answers are compared lower-cased and trimmed (the app does the same)."""
    return hashlib.sha256(answer.strip().lower().encode()).hexdigest()


def stage(sid, en, fr, answers):
    return {"id": sid, "q": {"en": en, "fr": fr}, "answers_sha256": sorted({norm_sha(a) for a in answers})}


def night_shift():
    rnd = random.Random(312)
    attacker, ua = "198.51.100.23", "Mozilla/5.0 (X11; Linux x86_64) night-run/2.1"
    normal = ["203.0.113.5", "203.0.113.17", "192.0.2.40", "192.0.2.77"]
    pages = ["/", "/shop", "/shop/item/12", "/shop/item/31", "/cart", "/img/logo.png", "/about"]
    lines = []
    t = 0

    def log(ip, req, code, size, agent="Mozilla/5.0 (Android 14; Mobile)"):
        nonlocal t
        t += rnd.randint(3, 40)
        h, m, s = 2 + t // 3600, (t // 60) % 60, t % 60
        lines.append(f'{ip} - - [12/Dec/2026:{h:02d}:{m:02d}:{s:02d} +0000] "{req} HTTP/1.1" {code} {size} "-" "{agent}"')

    for _ in range(60):
        log(rnd.choice(normal), f"GET {rnd.choice(pages)}", 200, rnd.randint(300, 9000))
    log("203.0.113.17", "POST /account/avatar", 200, 112)
    for p in ["/admin", "/backup.zip", "/.git/config", "/upload", "/account/avatar", "/uploads/"]:
        log(attacker, f"GET {p}", 404 if p != "/account/avatar" else 405, 153, ua)
        log(rnd.choice(normal), f"GET {rnd.choice(pages)}", 200, rnd.randint(300, 9000))
    log(attacker, "POST /account/avatar", 200, 112, ua)
    log("192.0.2.40", "POST /account/avatar", 200, 112)
    for _ in range(8):
        log(rnd.choice(normal), f"GET {rnd.choice(pages)}", 200, rnd.randint(300, 9000))
    log(attacker, "GET /uploads/avatar_5512.jpg", 200, 2210, ua)
    for _ in range(20):
        log(rnd.choice(normal), f"GET {rnd.choice(pages)}", 200, rnd.randint(300, 9000))
    ev.write("mix-01", "access.log", "\n".join(lines) + "\n")

    jpeg = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00" + bytes(rnd.randrange(256) for _ in range(900)) + b"\xff\xd9"
    ev.write("mix-01", "uploads/avatar_5509.jpg", jpeg)          # 203.0.113.17, a real photo
    ev.write("mix-01", "uploads/avatar_5513.jpg", jpeg[:12] + bytes(rnd.randrange(256) for _ in range(700)) + b"\xff\xd9")  # 192.0.2.40
    # The intruder's upload: a zip named like a photo. Inside, an inert script and the loot.
    flag = b"MOBSEC{from_log_to_loot}"
    key = 0x5A
    loot = bytes(b ^ key for b in b"customers.csv export, 1 row kept for the exercise\n" + flag + b"\n")
    stage2 = ("#!/bin/sh\n# MOBSEC training sample: inert, it only prints. Never run unknown scripts.\n"
              'REPORT="sync.night-run.example.invalid"\nKEY=90  # one byte, applied to loot.bin with XOR\n'
              'echo "would send loot.bin to $REPORT (training sample: nothing happens)"\n')
    gz = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=gz, mtime=0) as g:
        g.write(stage2.encode())
    dropper = ("#!/bin/sh\n# cache warmer\nP='" + base64.b64encode(gz.getvalue()).decode() + "'\n"
               "# echo \"$P\" | base64 -d | gunzip | sh\necho done\n")
    ev.write("mix-01", "uploads/avatar_5512.jpg", ev.zip_bytes([("warm.sh", dropper.encode()), ("loot.bin", loot)]))
    ev.write("mix-01", "README.txt",
             "Saturday 03:12, the shop's monitoring raised an alert and then went quiet.\n"
             "You have the web server's access.log and its uploads/ folder, copied at 04:00.\n"
             "Find out what happened and what was taken. The flag is in what was taken.\n"
             "Rules: work on these copies only; nothing here needs a network.\n")
    ev.lab(id="mix-01", title={"en": "Saturday night at the shop", "fr": "Samedi soir à la boutique"},
           mode="unguided", level=7, minutes=35, mixed=True,
           skills=["logs", "web", "forensics", "malware", "crypto"], tools=["grep", "file", "unzip", "base64", "python3"],
           domain="mixed", concepts=["log_analysis", "file_signature", "static_analysis", "ioc", "xor"],
           objective={"en": "Trace the intruder in the web log, find their upload, decode it without running it, recover the loot.",
                      "fr": "Suis l'intrus dans le journal web, trouve son envoi, décode-le sans l'exécuter, récupère le butin."},
           steps={}, hints={"en": ["Start with who did what, and when: one visitor behaves very differently from the others.",
                                   "That visitor's upload is named like a photo. Ask the file what it really is.",
                                   "Read the script inside without running it: its payload is encoded and compressed, and it names a key for the other file."],
                            "fr": ["Commence par qui a fait quoi, et quand : un visiteur se comporte très différemment des autres.",
                                   "L'envoi de ce visiteur porte un nom de photo. Demande au fichier ce qu'il est vraiment.",
                                   "Lis le script à l'intérieur sans l'exécuter : sa charge est encodée et compressée, et elle nomme une clé pour l'autre fichier."]},
           solution={"en": f"In access.log, {attacker} (user agent night-run/2.1) probes /admin, /backup.zip, /.git/config, then POSTs to /account/avatar and fetches /uploads/avatar_5512.jpg. That upload starts with PK: a zip. It holds warm.sh, whose P variable is base64 of gzip; decoded (never run), it names the report host sync.night-run.example.invalid and KEY=90. loot.bin XOR 90 gives the stolen row and the flag.",
                     "fr": f"Dans access.log, {attacker} (agent night-run/2.1) sonde /admin, /backup.zip, /.git/config, puis envoie à /account/avatar et récupère /uploads/avatar_5512.jpg. Ce fichier commence par PK : un zip. Il contient warm.sh, dont la variable P est du gzip en base64 ; décodé (jamais exécuté), il nomme l'hôte sync.night-run.example.invalid et KEY=90. loot.bin XOR 90 donne la ligne volée et le drapeau."},
           flag=flag.decode(),
           stages=[stage("who", "Which address did the intruder use?", "Quelle adresse l'intrus a-t-il utilisée ?", [attacker]),
                   stage("what", "Which uploaded file is theirs, and what is it really? Answer its true format.",
                         "Quel fichier envoyé est le sien, et qu'est-il vraiment ? Réponds son vrai format.", ["zip", "zip archive", "archive zip"]),
                   stage("where", "Which host would their tool report to?", "À quel hôte leur outil ferait-il son rapport ?",
                         ["sync.night-run.example.invalid"])])


def monday_morning():
    rnd = random.Random(915)
    attacker = "203.0.113.66"
    users = {"amina": "harbour_lights_7", "bilal": "sunset_over_tiris", "chloe": "blue_door_42"}
    lines = []
    t = 0

    def auth(msg):
        nonlocal t
        t += rnd.randint(1, 9)
        lines.append(f"Dec 14 0{6 + t // 3600}:{(t // 60) % 60:02d}:{t % 60:02d} gw sshd[{4000 + len(lines)}]: {msg}")

    auth("Accepted publickey for amina from 192.0.2.10 port 50122 ssh2")
    for i in range(140):
        u = rnd.choice(["admin", "root", "bilal", "test", "oracle", "bilal"])
        auth(f"Failed password for {'invalid user ' if u in ('admin', 'test', 'oracle') else ''}{u} from {attacker} port {40000 + i} ssh2")
        if i % 37 == 0:
            auth(f"Failed password for chloe from 192.0.2.31 port {51000 + i} ssh2")
    auth(f"Accepted password for bilal from {attacker} port 40141 ssh2")
    auth("Accepted password for chloe from 192.0.2.31 port 51200 ssh2")
    ev.write("mix-02", "auth.log", "\n".join(lines) + "\n")

    words = ["123456", "password", "qwerty", "letmein", "dragon", "monkey", "sunshine", "welcome1"]
    words += [w for w in users.values()]
    words += [f"{a}_{b}_{n}" for a, b, n in [("green", "river", 3), ("old", "bridge", 9), ("red", "sand", 11), ("quiet", "dune", 5)]]
    rnd.shuffle(words)
    ev.write("mix-02", "banned_passwords.txt", "\n".join(words) + "\n")
    for u, pw in users.items():
        salt = hashlib.sha256(("s" + u).encode()).hexdigest()[:12]
        vault = f"owner: {u}\nsalt: {salt}\nsha256(salt+password): {hashlib.sha256((salt + pw).encode()).hexdigest()}\n"
        gz = io.BytesIO()
        with gzip.GzipFile(filename="", mode="wb", fileobj=gz, mtime=0) as g:
            g.write(vault.encode())
        ev.write("mix-02", f"home/{u}/backup.dat", gz.getvalue())
        ev.write("mix-02", f"home/{u}/notes.txt", {"amina": "rotate the gateway keys in January\n",
                                                    "bilal": "remember: new password policy from the banned list!\n",
                                                    "chloe": "printer on floor 2 is broken again\n"}[u])
    ev.write("mix-02", "README.txt",
             "Monday morning, the gateway team found a session nobody remembers opening.\n"
             "You have the gateway's auth.log, a copy of /home, and the company's banned-password list.\n"
             "The flag is MOBSEC{<the password the intruder used>}.\n"
             "All names and addresses are fictional.\n")
    flag = "MOBSEC{" + users["bilal"] + "}"
    ev.lab(id="mix-02", title={"en": "The gateway session", "fr": "La session de la passerelle"},
           mode="unguided", level=6, minutes=30, mixed=True,
           skills=["logs", "forensics", "passwords", "crypto"], tools=["grep", "file", "gunzip", "python3"],
           domain="mixed", concepts=["auth_log", "file_signature", "salted_hash", "dictionary_attack"],
           objective={"en": "Find the account the intruder used, read its backup, recover the password it holds.",
                      "fr": "Trouve le compte utilisé par l'intrus, lis sa sauvegarde, retrouve le mot de passe qu'elle protège."},
           steps={}, hints={"en": ["Which session did nobody expect? Find who opened it, from where, and what happened just before.",
                                   "That account's home holds a file whose name says nothing about its format. Ask the file.",
                                   "The content is a salt and a hash. The company list is your candidate set: same salt, compare."],
                            "fr": ["Quelle session personne n'attendait ? Trouve qui l'a ouverte, d'où, et ce qui s'est passé juste avant.",
                                   "Le dossier de ce compte contient un fichier dont le nom ne dit rien de son format. Interroge le fichier.",
                                   "Le contenu est un sel et une empreinte. La liste de l'entreprise est ton ensemble de candidats : même sel, compare."]},
           solution={"en": f"auth.log shows 140 failures from {attacker} (admin, root, bilal…) then 'Accepted password for bilal' from the same address: a brute force that worked. home/bilal/backup.dat starts with 1f 8b: gzip. It holds a salt and sha256(salt+password). Hashing each word of banned_passwords.txt with that salt finds sunset_over_tiris. chloe's success comes from her usual address after her own typos, and amina uses a key: both are noise.",
                     "fr": f"auth.log montre 140 échecs depuis {attacker} (admin, root, bilal…) puis « Accepted password for bilal » depuis la même adresse : une force brute réussie. home/bilal/backup.dat commence par 1f 8b : du gzip. Il contient un sel et sha256(sel+mot de passe). Hacher chaque mot de banned_passwords.txt avec ce sel trouve sunset_over_tiris. La réussite de chloe vient de son adresse habituelle après ses propres fautes de frappe, et amina utilise une clé : du bruit."},
           flag=flag,
           stages=[stage("who", "Which account did the intruder get into?", "Dans quel compte l'intrus est-il entré ?", ["bilal"]),
                   stage("from", "From which address?", "Depuis quelle adresse ?", [attacker]),
                   stage("what", "What is that account's backup.dat really? Answer its true format.",
                         "Qu'est vraiment le backup.dat de ce compte ? Réponds son vrai format.", ["gzip", "gz", "gzip compressed"])])


def main():
    for d in IDS:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    night_shift()
    monday_morning()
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
    print(f"{len(ev.NEW)} mixed labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
