#!/usr/bin/env python3
"""Builds MOBSEC's labs into app/assets/mobsec/labs/<id>/ and the catalogue labs.json.

Each lab is a folder copied into the built-in Linux (Alpine, under proot) at /root/labs/<id>:
- files/: what the student investigates;
- start.sh: starts the lab's local services (127.0.0.1 only), if any;
- the manifest (in labs.json): title, mode, difficulty, skills, required tools, objective,
  hints, and the SHA-256 of the flag. The flag itself is never stored in the catalogue: it is
  only inside the lab's files, where the student must find it.

Flags are fixed per lab (MOBSEC{...}) so a judge can repeat the demo.

    python3 build_labs.py
"""
import base64
import codecs
import hashlib
import json
import os
import shutil
import struct
import tarfile
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "build")  # expanded labs, for review
ASSETS = os.path.join(HERE, "..", "app", "assets", "mobsec", "labs")  # one .tar.gz per lab


def sha(s):
    return hashlib.sha256(s.encode()).hexdigest()


def write(lab, rel, content, mode=0o644):
    p = os.path.join(OUT, lab, "files", rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(content.encode() if isinstance(content, str) else content)
    os.chmod(p, mode)


def start(lab, script):
    p = os.path.join(OUT, lab, "start.sh")
    with open(p, "w") as f:
        f.write("#!/bin/sh\n# Starts this lab's services on 127.0.0.1. Run from /root/labs/" + lab + ".\ncd \"$(dirname \"$0\")/files\"\n" + script)
    os.chmod(p, 0o755)


def png_with_text(key, value):
    """A tiny valid 8x8 grey PNG with a tEXt metadata chunk."""
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + bytes([128] * 8) for _ in range(8))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 8, 8, 8, 0, 0, 0, 0))
            + chunk(b"tEXt", key.encode() + b"\x00" + value.encode())
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


LABS = []


def lab(**m):
    m["flag_sha256"] = sha(m.pop("flag"))
    LABS.append(m)


def main():
    if os.path.exists(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)

    # linux-01: hidden file
    f = "MOBSEC{hidden_files_start_with_a_dot}"
    write("linux-01", "README.txt", "Somewhere in this folder is a file you cannot see with a plain ls.\n")
    write("linux-01", "notes/todo.txt", "buy coffee\nlearn ls -la\n")
    write("linux-01", "notes/.secret/.flag", f + "\n")
    write("linux-01", "photos/readme.txt", "nothing here\n")
    lab(id="linux-01", title={"en": "Find the hidden file", "fr": "Trouve le fichier caché"}, mode="guided", level=0,
        skills=["linux"], tools=[], minutes=5, flag=f,
        objective={"en": "A flag is hidden in a file whose name starts with a dot. Find it and read it.",
                   "fr": "Un drapeau est caché dans un fichier dont le nom commence par un point. Trouve-le et lis-le."},
        steps={"en": ["Go to the lab: cd /root/labs/linux-01/files", "List everything, hidden files included: ls -la",
                      "Search all folders: find . -name '.*'", "Read the file you found with cat"],
               "fr": ["Va dans le lab : cd /root/labs/linux-01/files", "Liste tout, fichiers cachés compris : ls -la",
                      "Cherche dans tous les dossiers : find . -name '.*'", "Lis le fichier trouvé avec cat"]},
        hints={"en": ["Plain ls hides names that start with a dot.", "find can search every folder at once."],
               "fr": ["ls tout seul cache les noms qui commencent par un point.", "find peut chercher dans tous les dossiers d'un coup."]})

    # linux-02: permissions
    f = "MOBSEC{chmod_gives_you_the_key}"
    write("linux-02", "README.txt", "flag.txt is here, but nobody may read it. You own it, so you can change that.\n")
    # Shipped readable (git and the app's assets must read it); the app runs chmod 000 on it
    # when it installs the lab (manifest "perms").
    write("linux-02", "flag.txt", f + "\n")
    lab(id="linux-02", title={"en": "Locked file", "fr": "Fichier verrouillé"}, mode="guided", level=0, perms=[["flag.txt", "000"]],
        skills=["linux", "permissions"], tools=[], minutes=5, flag=f,
        objective={"en": "Read flag.txt. Its permissions forbid it: fix them first.",
                   "fr": "Lis flag.txt. Ses permissions l'interdisent : corrige-les d'abord."},
        steps={"en": ["cd /root/labs/linux-02/files", "Look at the permissions: ls -l flag.txt (----------)",
                      "Try to read it: cat flag.txt (Permission denied)", "Give yourself read permission: chmod u+r flag.txt",
                      "Read it again"],
               "fr": ["cd /root/labs/linux-02/files", "Regarde les permissions : ls -l flag.txt (----------)",
                      "Essaie de le lire : cat flag.txt (Permission denied)", "Donne-toi le droit de lecture : chmod u+r flag.txt",
                      "Relis-le"]},
        hints={"en": ["The owner can always change a file's permissions.", "u+r adds read permission for the owner."],
               "fr": ["Le propriétaire peut toujours changer les permissions d'un fichier.", "u+r ajoute la lecture pour le propriétaire."]})

    # crypto-01: encoding chain
    f = "MOBSEC{encoding_is_not_encryption}"
    layer = base64.b64encode(codecs.encode(f, "rot13").encode().hex().encode()).decode()
    write("crypto-01", "message.txt", layer + "\n")
    write("crypto-01", "README.txt", "We intercepted message.txt. It was encoded three times: base64, then hexadecimal inside, then ROT13 inside that.\n")
    lab(id="crypto-01", title={"en": "Decode the message", "fr": "Décode le message"}, mode="guided", level=1,
        skills=["crypto"], tools=[], minutes=10, flag=f,
        objective={"en": "Undo the three encodings of message.txt to read the flag.",
                   "fr": "Défais les trois encodages de message.txt pour lire le drapeau."},
        steps={"en": ["cd /root/labs/crypto-01/files", "Undo base64: base64 -d message.txt",
                      "Undo hexadecimal: base64 -d message.txt | xxd -r -p (or use python3)",
                      "Undo ROT13: ... | tr 'A-Za-z' 'N-ZA-Mn-za-m'"],
               "fr": ["cd /root/labs/crypto-01/files", "Défais le base64 : base64 -d message.txt",
                      "Défais l'hexadécimal : base64 -d message.txt | xxd -r -p (ou avec python3)",
                      "Défais le ROT13 : ... | tr 'A-Za-z' 'N-ZA-Mn-za-m'"]},
        hints={"en": ["Each step's output is the next step's input: chain them with |.", "ROT13 is undone by ROT13 itself."],
               "fr": ["La sortie de chaque étape est l'entrée de la suivante : enchaîne-les avec |.", "Le ROT13 se défait avec le ROT13 lui-même."]})

    # logs-01: auth log investigation
    lines = []
    import random
    rng = random.Random(7)
    users = ["alice", "bob", "carol", "dave"]
    for h in range(8, 20):
        for _ in range(rng.randint(2, 5)):
            u = rng.choice(users)
            ip = f"10.0.0.{rng.randint(10, 60)}"
            lines.append((h, rng.randint(0, 59), f"sshd[{rng.randint(1000, 9999)}]: Accepted password for {u} from {ip} port {rng.randint(40000, 60000)} ssh2"))
    for m in range(5, 25):
        lines.append((3, m, f"sshd[{rng.randint(1000, 9999)}]: Failed password for root from 203.0.113.77 port {rng.randint(40000, 60000)} ssh2"))
    lines.append((3, 26, "sshd[4242]: Accepted password for backup from 203.0.113.77 port 51515 ssh2"))
    lines.sort()
    log = "".join(f"Dec 14 {h:02d}:{m:02d}:{rng.randint(0, 59):02d} srv1 {t}\n" for h, m, t in lines)
    write("logs-01", "auth.log", log)
    write("logs-01", "README.txt", "Someone got into srv1 during the night. Find which account was broken into.\nThe flag is MOBSEC{account_ip}, for example MOBSEC{alice_10.0.0.1}.\n")
    lab(id="logs-01", title={"en": "Who logged in at night?", "fr": "Qui s'est connecté la nuit ?"}, mode="semi-guided", level=2,
        skills=["logs", "linux"], tools=[], minutes=15, flag="MOBSEC{backup_203.0.113.77}",
        objective={"en": "Read auth.log, find the night-time break-in and which account it used. Answer MOBSEC{account_ip}.",
                   "fr": "Lis auth.log, trouve l'intrusion de la nuit et le compte utilisé. Réponds MOBSEC{compte_ip}."},
        steps={}, hints={"en": ["Failed passwords followed by a success from the same address is the classic pattern.", "grep Accepted auth.log"],
                         "fr": ["Des échecs de mot de passe suivis d'un succès depuis la même adresse : c'est le schéma classique.", "grep Accepted auth.log"]})

    # web-01: robots.txt reveals the admin page (python3 http.server, 127.0.0.1:8080)
    f = "MOBSEC{robots_txt_is_a_map}"
    write("web-01", "site/index.html", "<html><body><h1>Shop</h1><p>Welcome to our shop.</p></body></html>\n")
    write("web-01", "site/robots.txt", "User-agent: *\nDisallow: /admin-7f3/\n")
    write("web-01", "site/admin-7f3/index.html", f"<html><body><h1>Admin</h1><p>{f}</p></body></html>\n")
    start("web-01", "python3 -m http.server 8080 --bind 127.0.0.1 --directory site > ../server.log 2>&1 &\necho $! > ../server.pid\n")
    lab(id="web-01", title={"en": "Hidden admin page", "fr": "Page admin cachée"}, mode="semi-guided", level=3,
        skills=["web", "http"], tools=["python3", "curl"], minutes=10, flag=f, port=8080,
        objective={"en": "A shop runs on http://127.0.0.1:8080. Its admin page is not linked anywhere. Find it.",
                   "fr": "Une boutique tourne sur http://127.0.0.1:8080. Sa page admin n'est liée nulle part. Trouve-la."},
        steps={}, hints={"en": ["Sites tell search engines what not to index.", "curl http://127.0.0.1:8080/robots.txt"],
                         "fr": ["Les sites disent aux moteurs de recherche quoi ne pas indexer.", "curl http://127.0.0.1:8080/robots.txt"]})

    # net-01: a TCP service on 127.0.0.1:9001 that answers a magic word
    f = "MOBSEC{you_spoke_the_protocol}"
    write("net-01", "service.py", (
        "import socketserver\n"
        "class H(socketserver.StreamRequestHandler):\n"
        "    def handle(self):\n"
        "        self.wfile.write(b'MOBSEC lab service. Say HELLO.\\n')\n"
        "        line = self.rfile.readline().strip()\n"
        "        if line == b'HELLO':\n"
        "            self.wfile.write(b'Hi. The flag is " + f.encode().decode() + "\\n')\n"
        "        else:\n"
        "            self.wfile.write(b'I only understand HELLO.\\n')\n"
        "socketserver.TCPServer.allow_reuse_address = True\n"
        "socketserver.TCPServer(('127.0.0.1', 9001), H).serve_forever()\n"))
    start("net-01", "python3 service.py > ../server.log 2>&1 &\necho $! > ../server.pid\n")
    lab(id="net-01", title={"en": "Talk to the service", "fr": "Parle au service"}, mode="unguided", level=4,
        skills=["networking"], tools=["python3", "nc"], minutes=10, flag=f, port=9001,
        objective={"en": "Something listens on 127.0.0.1. Find the port, talk to it, get the flag.",
                   "fr": "Quelque chose écoute sur 127.0.0.1. Trouve le port, parle-lui, obtiens le drapeau."},
        steps={}, hints={"en": [], "fr": []})

    # forensics-01: flag in image metadata
    f = "MOBSEC{metadata_tells_stories}"
    write("forensics-01", "holiday.png", png_with_text("Comment", f))
    write("forensics-01", "README.txt", "A photo was shared online. What does it reveal besides the picture?\n")
    lab(id="forensics-01", title={"en": "What's in the picture?", "fr": "Que cache l'image ?"}, mode="unguided", level=6,
        skills=["forensics"], tools=[], minutes=10, flag=f,
        objective={"en": "Find the flag hidden in holiday.png.", "fr": "Trouve le drapeau caché dans holiday.png."},
        steps={}, hints={"en": [], "fr": []})

    # One archive per lab (keeps hidden files and modes), with its SHA-256 in the catalogue.
    if os.path.exists(ASSETS):
        shutil.rmtree(ASSETS)
    os.makedirs(ASSETS)
    for m in LABS:
        path = os.path.join(ASSETS, f"{m['id']}.tar.gz")
        with tarfile.open(path, "w:gz", format=tarfile.GNU_FORMAT) as t:
            def clean(info):
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                info.mtime = 0
                return info
            t.add(os.path.join(OUT, m["id"]), arcname=m["id"], filter=clean)
        m["archive"] = f"labs/{m['id']}.tar.gz"
        m["archive_sha256"] = hashlib.sha256(open(path, "rb").read()).hexdigest()
        m["size_kb"] = round(os.path.getsize(path) / 1024, 1)
    with open(os.path.join(ASSETS, "..", "labs.json"), "w", encoding="utf-8") as fh:
        json.dump({"version": 1, "labs": LABS}, fh, ensure_ascii=False, indent=1)
    print(f"{len(LABS)} labs → {OUT}")


if __name__ == "__main__":
    main()
