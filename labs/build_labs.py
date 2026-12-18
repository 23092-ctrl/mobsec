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


# A small wordlist shared by the password labs: common passwords and patterns (public knowledge).
WORDS = (["123456", "password", "123456789", "qwerty", "abc123", "111111", "letmein", "iloveyou", "admin", "welcome",
          "monkey", "dragon", "football", "sunshine", "princess", "master", "shadow", "superman", "trustno1", "azerty",
          "soleil", "bonjour", "motdepasse", "nouakchott", "mauritanie", "chinguetti", "sahara", "desert", "camel",
          "orange", "secret", "hello", "freedom", "whatever", "qazwsx", "passw0rd", "starwars", "pokemon", "ninja"]
         + [f"{w}{y}" for w in ["summer", "winter", "spring", "admin", "user", "test", "student", "cyber"] for y in range(2018, 2027)])


def http_service(lab, port, handler_body):
    """A small Python HTTP service on 127.0.0.1:port, written into the lab's files."""
    write(lab, "server.py", (
        "import http.server, base64\n"
        "class H(http.server.BaseHTTPRequestHandler):\n"
        "    def log_message(self, *a):\n"
        "        pass\n"
        "    def send(self, code, body, headers=()):\n"
        "        self.send_response(code)\n"
        "        for k, v in headers:\n"
        "            self.send_header(k, v)\n"
        "        self.send_header('Content-Type', 'text/html')\n"
        "        self.end_headers()\n"
        "        self.wfile.write(body.encode())\n"
        + handler_body +
        f"http.server.HTTPServer(('127.0.0.1', {port}), H).serve_forever()\n"))
    start(lab, "python3 server.py > ../server.log 2>&1 &\necho $! > ../server.pid\n")


def pcap(packets):
    """A pcap file of IPv4/TCP packets (src, dst, sport, dport, payload)."""
    out = struct.pack("<IHHiIII", 0xA1B2C3D4, 2, 4, 0, 0, 65535, 1)
    seq = 1000
    for i, (src, dst, sp, dp, payload) in enumerate(packets):
        tcp = struct.pack(">HHIIBBHHH", sp, dp, seq, 0, 0x50, 0x18, 65535, 0, 0) + payload
        seq += len(payload)
        ip = bytearray(struct.pack(">BBHHHBBH4s4s", 0x45, 0, 20 + len(tcp), i, 0x4000, 64, 6, 0,
                                   bytes(map(int, src.split("."))), bytes(map(int, dst.split(".")))))
        csum = sum(struct.unpack(">10H", bytes(ip)))
        csum = (csum & 0xFFFF) + (csum >> 16)
        struct.pack_into(">H", ip, 10, ~csum & 0xFFFF)
        frame = b"\x00" * 12 + b"\x08\x00" + bytes(ip) + tcp
        out += struct.pack("<IIII", 1734000000 + i, 0, len(frame), len(frame)) + frame
    return out


def more_labs():
    import hashlib as h
    import random
    import subprocess
    import tempfile

    # linux-03: grep through many files
    f = "MOBSEC{grep_finds_needles}"
    rng = random.Random(3)
    for i in range(120):
        lines = [f"note {i}: " + " ".join(rng.choice(["alpha", "beta", "gamma", "delta", "omega"]) for _ in range(8)) for _ in range(5)]
        if i == 87:
            lines.insert(2, f"the flag is {f}")
        write("linux-03", f"notes/note_{i:03d}.txt", "\n".join(lines) + "\n")
    lab(id="linux-03", title={"en": "Needle in a haystack", "fr": "Une aiguille dans une botte de foin"}, mode="guided", level=0,
        skills=["linux"], tools=[], minutes=5, flag=f,
        objective={"en": "120 notes, one contains the flag. Search them all at once.", "fr": "120 notes, une contient le drapeau. Cherche dans toutes d'un coup."},
        steps={"en": ["cd /root/labs/linux-03/files", "Search every file for MOBSEC: grep -r MOBSEC notes/"],
               "fr": ["cd /root/labs/linux-03/files", "Cherche MOBSEC dans tous les fichiers : grep -r MOBSEC notes/"]},
        hints={"en": ["grep -r searches inside every file of a folder."], "fr": ["grep -r cherche dans tous les fichiers d'un dossier."]})

    # linux-04: count with pipes
    rng = random.Random(4)
    levels = [rng.choice(["INFO", "INFO", "INFO", "WARN", "ERROR"]) for _ in range(400)]
    n_err = levels.count("ERROR")
    write("linux-04", "app.log", "".join(f"2026-12-{(i % 28) + 1:02d} {lv} request {i} handled\n" for i, lv in enumerate(levels)))
    lab(id="linux-04", title={"en": "Count the errors", "fr": "Compte les erreurs"}, mode="guided", level=0,
        skills=["linux", "logs"], tools=[], minutes=5, flag=f"MOBSEC{{{n_err}}}",
        objective={"en": "How many ERROR lines does app.log contain? The flag is MOBSEC{number}.",
                   "fr": "Combien de lignes ERROR contient app.log ? Le drapeau est MOBSEC{nombre}."},
        steps={"en": ["cd /root/labs/linux-04/files", "Keep only the ERROR lines: grep ERROR app.log", "Count them: grep ERROR app.log | wc -l"],
               "fr": ["cd /root/labs/linux-04/files", "Garde seulement les lignes ERROR : grep ERROR app.log", "Compte-les : grep ERROR app.log | wc -l"]},
        hints={"en": ["The | sends one command's output into the next."], "fr": ["Le | envoie la sortie d'une commande dans la suivante."]})

    # linux-05: nested archives
    f = "MOBSEC{archives_inside_archives}"
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, "flag.txt"), "w").write(f + "\n")
        subprocess.run(["zip", "-q", "inner.zip", "flag.txt"], cwd=d, check=True)
        subprocess.run(["tar", "czf", "middle.tar.gz", "inner.zip"], cwd=d, check=True)
        subprocess.run(["tar", "cf", "package.tar", "middle.tar.gz"], cwd=d, check=True)
        write("linux-05", "package.tar", open(os.path.join(d, "package.tar"), "rb").read())
    lab(id="linux-05", title={"en": "Russian dolls", "fr": "Poupées russes"}, mode="semi-guided", level=0,
        skills=["linux"], tools=["file", "unzip"], minutes=8, flag=f,
        objective={"en": "package.tar holds an archive, which holds another one… Open them all.", "fr": "package.tar contient une archive, qui en contient une autre… Ouvre-les toutes."},
        steps={}, hints={"en": ["file NAME tells you what kind of archive it is.", "tar xf, tar xzf and unzip open the three kinds."],
                         "fr": ["file NOM te dit quel genre d'archive c'est.", "tar xf, tar xzf et unzip ouvrent les trois genres."]})

    # linux-06: a process with the flag in its arguments
    f = "MOBSEC{ps_shows_everything}"
    write("linux-06", "README.txt", "A background program was started with a secret on its command line.\n")
    start("linux-06", f"python3 -c 'import time; time.sleep(10**9)' {f} > /dev/null 2>&1 &\necho $! > ../server.pid\n")
    lab(id="linux-06", title={"en": "The talkative process", "fr": "Le processus bavard"}, mode="semi-guided", level=0,
        skills=["linux"], tools=["python3"], minutes=5, flag=f, port=0, service=True,
        objective={"en": "Start the lab, then find the running program and read its command line.", "fr": "Démarre le lab, puis trouve le programme en cours et lis sa ligne de commande."},
        steps={}, hints={"en": ["ps aux lists every process with its full command."], "fr": ["ps aux liste chaque processus avec sa commande complète."]})

    # crypto-02: which file matches the hash
    rng = random.Random(5)
    target = None
    for i in range(20):
        content = f"backup {i}\n" + ("" if i != 13 else "MOBSEC{hashes_identify_files}\n") + "".join(rng.choice("abcdef0123") for _ in range(40)) + "\n"
        write("crypto-02", f"backups/backup_{i:02d}.txt", content)
        if i == 13:
            target = h.sha256(content.encode()).hexdigest()
    write("crypto-02", "README.txt", f"Only one backup is genuine. Its SHA-256 is:\n{target}\nFind it; the flag is inside.\n")
    lab(id="crypto-02", title={"en": "The genuine backup", "fr": "La vraie sauvegarde"}, mode="guided", level=1,
        skills=["crypto"], tools=[], minutes=5, flag="MOBSEC{hashes_identify_files}",
        objective={"en": "Find the backup whose SHA-256 matches the one in README.txt.", "fr": "Trouve la sauvegarde dont le SHA-256 correspond à celui de README.txt."},
        steps={"en": ["cd /root/labs/crypto-02/files", "Hash them all: sha256sum backups/*", f"Find the match: sha256sum backups/* | grep {target[:8]}"],
               "fr": ["cd /root/labs/crypto-02/files", "Calcule toutes les empreintes : sha256sum backups/*", f"Trouve la bonne : sha256sum backups/* | grep {target[:8]}"]},
        hints={"en": ["A hash is a fingerprint: same content, same hash."], "fr": ["Une empreinte identifie un contenu : même contenu, même empreinte."]})

    # pass-01: crack a raw MD5 with john
    pw = "sunshine"
    write("pass-01", "hash.txt", f"admin:{h.md5(pw.encode()).hexdigest()}\n")
    write("pass-01", "words.txt", "\n".join(WORDS) + "\n")
    write("pass-01", "README.txt", "We found the admin's password hash (raw MD5). The flag is MOBSEC{password}.\n")
    lab(id="pass-01", title={"en": "Crack the hash", "fr": "Casse l'empreinte"}, mode="guided", level=2,
        skills=["crypto", "passwords"], tools=["john"], minutes=10, flag=f"MOBSEC{{{pw}}}",
        objective={"en": "Find the password behind the MD5 hash with a wordlist attack.", "fr": "Retrouve le mot de passe derrière l'empreinte MD5 par une attaque par dictionnaire."},
        steps={"en": ["cd /root/labs/pass-01/files", "Install john from the Toolbox", "john --format=raw-md5 --wordlist=words.txt hash.txt", "Show the result: john --show --format=raw-md5 hash.txt"],
               "fr": ["cd /root/labs/pass-01/files", "Installe john depuis la Boîte à outils", "john --format=raw-md5 --wordlist=words.txt hash.txt", "Affiche le résultat : john --show --format=raw-md5 hash.txt"]},
        hints={"en": ["An unsalted MD5 of a common word falls in seconds: that is why sites salt and slow down hashes."],
               "fr": ["Un MD5 sans sel d'un mot courant tombe en quelques secondes : c'est pour ça que les sites salent et ralentissent les empreintes."]})

    # pass-02: brute-force an HTTP Basic login with hydra
    pw = "chinguetti"
    f = "MOBSEC{weak_passwords_fall_fast}"
    http_service("pass-02", 8081,
        "    def do_GET(self):\n"
        "        auth = self.headers.get('Authorization', '')\n"
        f"        if auth == 'Basic ' + base64.b64encode(b'admin:{pw}').decode():\n"
        f"            self.send(200, '<h1>Welcome admin</h1><p>{f}</p>')\n"
        "        else:\n"
        "            self.send(401, 'Login required', [('WWW-Authenticate', 'Basic realm=router')])\n")
    write("pass-02", "words.txt", "\n".join(WORDS) + "\n")
    write("pass-02", "README.txt", "A 'router' admin page runs on http://127.0.0.1:8081. The user is admin. words.txt may help.\n")
    lab(id="pass-02", title={"en": "Brute-force the router", "fr": "Force brute sur le routeur"}, mode="semi-guided", level=2,
        skills=["passwords", "web"], tools=["python3", "hydra", "curl"], minutes=10, flag=f, port=8081,
        objective={"en": "Log in to the admin page on 127.0.0.1:8081 by trying the passwords of words.txt.", "fr": "Connecte-toi à la page admin sur 127.0.0.1:8081 en essayant les mots de passe de words.txt."},
        steps={}, hints={"en": ["hydra -l admin -P words.txt -s 8081 127.0.0.1 http-get /", "Then: curl -u admin:PASSWORD http://127.0.0.1:8081/"],
                         "fr": ["hydra -l admin -P words.txt -s 8081 127.0.0.1 http-get /", "Puis : curl -u admin:MOTDEPASSE http://127.0.0.1:8081/"]})

    # pass-03: a password-protected zip
    pw = "nouakchott"
    f = "MOBSEC{zip_passwords_are_weak}"
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, "flag.txt"), "w").write(f + "\n")
        subprocess.run(["zip", "-q", "-P", pw, "secret.zip", "flag.txt"], cwd=d, check=True)
        write("pass-03", "secret.zip", open(os.path.join(d, "secret.zip"), "rb").read())
    write("pass-03", "words.txt", "\n".join(WORDS) + "\n")
    lab(id="pass-03", title={"en": "The locked archive", "fr": "L'archive verrouillée"}, mode="unguided", level=2,
        skills=["passwords", "linux"], tools=["unzip"], minutes=10, flag=f,
        objective={"en": "Open secret.zip.", "fr": "Ouvre secret.zip."}, steps={}, hints={"en": [], "fr": []})

    # web-02: hidden directory, found with ffuf
    f = "MOBSEC{wordlists_find_hidden_paths}"
    write("web-02", "site/index.html", "<html><body><h1>Company</h1><p>Nothing to see here.</p></body></html>\n")
    write("web-02", "site/old-backup/index.html", f"<html><body><p>{f}</p></body></html>\n")
    write("web-02", "paths.txt", "\n".join(["admin", "login", "images", "css", "js", "api", "dev", "test", "old", "backup", "old-backup",
                                             "uploads", "private", "secret", "config", "temp", "files", "docs", "static", "assets"]) + "\n")
    start("web-02", "python3 -m http.server 8082 --bind 127.0.0.1 --directory site > ../server.log 2>&1 &\necho $! > ../server.pid\n")
    lab(id="web-02", title={"en": "Hidden folder", "fr": "Dossier caché"}, mode="semi-guided", level=3,
        skills=["web"], tools=["python3", "ffuf", "curl"], minutes=10, flag=f, port=8082,
        objective={"en": "A site on 127.0.0.1:8082 hides a folder. Find it with the names in paths.txt.", "fr": "Un site sur 127.0.0.1:8082 cache un dossier. Trouve-le avec les noms de paths.txt."},
        steps={}, hints={"en": ["ffuf -u http://127.0.0.1:8082/FUZZ/ -w paths.txt -mc 200"], "fr": ["ffuf -u http://127.0.0.1:8082/FUZZ/ -w paths.txt -mc 200"]})

    # web-03: response header
    f = "MOBSEC{headers_carry_secrets}"
    http_service("web-03", 8083,
        "    def do_GET(self):\n"
        f"        self.send(200, '<h1>Status page</h1><p>All systems normal.</p>', [('X-Debug-Token', '{f}')])\n")
    lab(id="web-03", title={"en": "Read the headers", "fr": "Lis les en-têtes"}, mode="guided", level=3,
        skills=["web", "http"], tools=["python3", "curl"], minutes=5, flag=f, port=8083,
        objective={"en": "The page on 127.0.0.1:8083 looks empty. Its HTTP headers are not.", "fr": "La page sur 127.0.0.1:8083 semble vide. Ses en-têtes HTTP, non."},
        steps={"en": ["Start the lab", "Show headers too: curl -i http://127.0.0.1:8083/"], "fr": ["Démarre le lab", "Affiche aussi les en-têtes : curl -i http://127.0.0.1:8083/"]},
        hints={"en": ["-i prints the response headers before the page."], "fr": ["-i affiche les en-têtes de la réponse avant la page."]})

    # web-04: trusting a cookie
    f = "MOBSEC{never_trust_the_client}"
    http_service("web-04", 8084,
        "    def do_GET(self):\n"
        "        if 'role=admin' in self.headers.get('Cookie', ''):\n"
        f"            self.send(200, '<h1>Admin panel</h1><p>{f}</p>')\n"
        "        else:\n"
        "            self.send(200, '<h1>Hello user</h1><p>Admins see more.</p>', [('Set-Cookie', 'role=user')])\n")
    lab(id="web-04", title={"en": "Promote yourself", "fr": "Donne-toi une promotion"}, mode="semi-guided", level=3,
        skills=["web", "http"], tools=["python3", "curl"], minutes=10, flag=f, port=8084,
        objective={"en": "The site on 127.0.0.1:8084 decides who is admin from a cookie you control.", "fr": "Le site sur 127.0.0.1:8084 décide qui est admin d'après un cookie que tu contrôles."},
        steps={}, hints={"en": ["Look at the Set-Cookie header with curl -i.", "curl -b 'role=…' sends a cookie."], "fr": ["Regarde l'en-tête Set-Cookie avec curl -i.", "curl -b 'role=…' envoie un cookie."]})

    # logs-02: web access log with an injection attempt
    rng = random.Random(9)
    rows = []
    for i in range(300):
        ip = f"192.0.2.{rng.randint(2, 90)}"
        path = rng.choice(["/", "/products", "/cart", "/login", "/products?id=3", "/about"])
        rows.append(f'{ip} - - [14/Dec/2026:10:{i % 60:02d}:{rng.randint(0, 59):02d} +0000] "GET {path} HTTP/1.1" 200 {rng.randint(300, 4000)}')
    rows.insert(211, "198.51.100.23 - - [14/Dec/2026:10:31:07 +0000] \"GET /products?id=3%20UNION%20SELECT%20username,password%20FROM%20users HTTP/1.1\" 500 120")
    write("logs-02", "access.log", "\n".join(rows) + "\n")
    write("logs-02", "README.txt", "One visitor tried to steal the users table. The flag is MOBSEC{ip_address}.\n")
    lab(id="logs-02", title={"en": "The SQL injection attempt", "fr": "La tentative d'injection SQL"}, mode="semi-guided", level=2,
        skills=["logs", "web"], tools=[], minutes=10, flag="MOBSEC{198.51.100.23}",
        objective={"en": "Find who tried a SQL injection in access.log.", "fr": "Trouve qui a tenté une injection SQL dans access.log."},
        steps={}, hints={"en": ["SQL keywords in a URL are suspicious: grep -i select access.log"], "fr": ["Des mots SQL dans une URL sont suspects : grep -i select access.log"]})

    # net-02: a password in a packet capture
    f = "MOBSEC{plaintext_protocols_leak}"
    write("net-02", "capture.pcap", pcap([
        ("10.0.0.5", "10.0.0.9", 51000, 80, b"GET /index.html HTTP/1.1\r\nHost: intranet\r\n\r\n"),
        ("10.0.0.9", "10.0.0.5", 80, 51000, b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok"),
        ("10.0.0.5", "10.0.0.9", 51001, 80, ("POST /login HTTP/1.1\r\nHost: intranet\r\nContent-Type: application/x-www-form-urlencoded\r\n\r\nuser=alice&password=" + f).encode()),
        ("10.0.0.9", "10.0.0.5", 80, 51001, b"HTTP/1.1 302 Found\r\nLocation: /home\r\n\r\n"),
    ]))
    lab(id="net-02", title={"en": "Sniffed password", "fr": "Mot de passe intercepté"}, mode="semi-guided", level=4,
        skills=["networking"], tools=["tcpdump"], minutes=10, flag=f,
        objective={"en": "capture.pcap recorded a login over plain HTTP. Read the password.", "fr": "capture.pcap a enregistré une connexion en HTTP non chiffré. Lis le mot de passe."},
        steps={}, hints={"en": ["tcpdump -r capture.pcap -A shows packet contents as text.", "Without tcpdump: strings capture.pcap"],
                         "fr": ["tcpdump -r capture.pcap -A montre le contenu des paquets en texte.", "Sans tcpdump : strings capture.pcap"]})

    # forensics-02: wrong extension
    f = "MOBSEC{trust_content_not_names}"
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, "notes.txt"), "w").write(f + "\n")
        subprocess.run(["zip", "-q", "r.zip", "notes.txt"], cwd=d, check=True)
        write("forensics-02", "report.pdf", open(os.path.join(d, "r.zip"), "rb").read())
    lab(id="forensics-02", title={"en": "Not really a PDF", "fr": "Pas vraiment un PDF"}, mode="unguided", level=6,
        skills=["forensics"], tools=["file", "unzip"], minutes=5, flag=f,
        objective={"en": "report.pdf will not open as a PDF. What is it?", "fr": "report.pdf ne s'ouvre pas comme un PDF. Qu'est-ce que c'est ?"},
        steps={}, hints={"en": [], "fr": []})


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
        skills=["crypto"], tools=["xxd"], minutes=10, flag=f,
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
        skills=["forensics"], tools=["strings"], minutes=10, flag=f,
        objective={"en": "Find the flag hidden in holiday.png.", "fr": "Trouve le drapeau caché dans holiday.png."},
        steps={}, hints={"en": [], "fr": []})

    more_labs()
    from hero_labs import hero_labs
    hero_labs(globals())
    LABS.sort(key=lambda m: (m["level"], m["id"]))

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
