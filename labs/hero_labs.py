"""Labs that take MOBSEC from zero to hero: every level from Linux basics to chained attacks.
Called from build_labs.py with its helpers; verify_labs.py solves each one with the real tools."""
import base64
import gzip
import hashlib
import io
import os
import random
import subprocess
import tempfile
import zipfile


def hero_labs(g):
    write, start, lab, http_service, pcap, WORDS = g["write"], g["start"], g["lab"], g["http_service"], g["pcap"], g["WORDS"]

    def L(en, fr):
        return {"en": en, "fr": fr}

    def service(id_, port, body):
        """A TCP service (Python socketserver) on 127.0.0.1:port."""
        write(id_, "service.py", (
            "import socketserver\n"
            "class H(socketserver.StreamRequestHandler):\n"
            "    def handle(self):\n" + body +
            "socketserver.ThreadingTCPServer.allow_reuse_address = True\n"
            f"socketserver.ThreadingTCPServer(('127.0.0.1', {port}), H).serve_forever()\n"))
        start(id_, "python3 service.py > ../server.log 2>&1 &\necho $! > ../server.pid\n")

    # ---- Level 1: Linux and networking -------------------------------------------------------------

    f = "MOBSEC{uid_zero_means_root}"
    users = ["root:x:0:0:root:/root:/bin/sh", "daemon:x:1:1:daemon:/usr/sbin:/sbin/nologin", "bin:x:2:2:bin:/bin:/sbin/nologin"]
    users += [f"user{i}:x:{1000 + i}:{1000 + i}::/home/user{i}:/bin/sh" for i in range(40)]
    users.insert(27, f"backupsvc:x:0:0:{f}:/var/backups:/bin/sh")
    write("linux-07", "passwd", "\n".join(users) + "\n")
    lab(id="linux-07", title=L("A second root", "Un deuxième root"), mode="guided", level=1, skills=["linux"], tools=[], minutes=5, flag=f,
        objective=L("This copy of /etc/passwd hides a second account with UID 0, which makes it root. Its comment field is the flag.",
                    "Cette copie de /etc/passwd cache un deuxième compte d'UID 0, donc root. Son champ commentaire est le drapeau."),
        steps=L(["cd /root/labs/linux-07/files", "Fields are separated by ':'; the 3rd is the UID.", "awk -F: '$3 == 0' passwd"],
                ["cd /root/labs/linux-07/files", "Les champs sont séparés par ':' ; le 3e est l'UID.", "awk -F: '$3 == 0' passwd"]),
        hints=L(["Only root should have UID 0."], ["Seul root devrait avoir l'UID 0."]))

    f = "MOBSEC{environment_shapes_programs}"
    write("linux-08", "run.sh", "#!/bin/sh\nif [ \"$MODE\" = debug ]; then\n  echo " + base64.b64encode(f.encode()).decode() + " | base64 -d\nelse\n  echo 'Normal mode. Nothing to show.'\nfi\n", 0o755)
    lab(id="linux-08", title=L("Debug mode", "Mode débogage"), mode="semi-guided", level=1, skills=["linux"], tools=[], minutes=5, flag=f,
        objective=L("run.sh prints the flag only in debug mode. Read it and find how to switch that on.",
                    "run.sh n'affiche le drapeau qu'en mode débogage. Lis-le et trouve comment l'activer."),
        steps={}, hints=L(["cat run.sh: it reads an environment variable.", "VAR=value ./run.sh sets a variable for one command."],
                          ["cat run.sh : il lit une variable d'environnement.", "VAR=valeur ./run.sh définit une variable pour une commande."]))

    f = "MOBSEC{find_filters_by_size}"
    rng = random.Random(8)
    for i in range(60):
        n = rng.choice([200, 512, 1000, 2048, 4096, 1336, 1338])
        write("linux-09", f"data/d{rng.randint(0, 9)}/file_{i:02d}.bin", bytes(rng.getrandbits(8) for _ in range(n)))
    body = (f + "\n").encode()
    write("linux-09", "data/d4/keep.bin", body + b"#" * (1337 - len(body)))
    lab(id="linux-09", title=L("The 1337-byte file", "Le fichier de 1337 octets"), mode="semi-guided", level=1, skills=["linux"], tools=[], minutes=8, flag=f,
        objective=L("Among 61 files in data/, the flag is in the one that is exactly 1337 bytes.", "Parmi 61 fichiers de data/, le drapeau est dans celui qui fait exactement 1337 octets."),
        steps={}, hints=L(["find can filter by size: -size 1337c (c = bytes)."], ["find filtre par taille : -size 1337c (c = octets)."]))

    f = "MOBSEC{banners_talk_first}"
    service("net-03", 9002, f"        self.wfile.write(b'220 mobsec-ftp 1.0 ready ({f})\\r\\n')\n")
    lab(id="net-03", title=L("Banner grab", "Récupérer la bannière"), mode="guided", level=1, skills=["networking"], tools=["python3", "nc"], minutes=5, flag=f, port=9002,
        objective=L("A service on 127.0.0.1:9002 introduces itself as soon as you connect.", "Un service sur 127.0.0.1:9002 se présente dès qu'on s'y connecte."),
        steps=L(["Start the lab", "nc 127.0.0.1 9002", "Ctrl-C to quit"], ["Démarre le lab", "nc 127.0.0.1 9002", "Ctrl-C pour quitter"]),
        hints=L(["Services often announce their name and version: that is how scanners identify them."], ["Les services annoncent souvent leur nom et version : c'est ainsi que les scanners les identifient."]))

    f = "MOBSEC{scan_then_connect}"
    service("net-04", 9157, f"        self.wfile.write(b'{f}\\n')\n")
    lab(id="net-04", title=L("Which port?", "Quel port ?"), mode="semi-guided", level=1, skills=["networking"], tools=["python3", "nmap", "nc"], minutes=8, flag=f, port=0, service=True,
        objective=L("A service listens somewhere between ports 9100 and 9200 on 127.0.0.1. Find it, then connect.",
                    "Un service écoute quelque part entre les ports 9100 et 9200 de 127.0.0.1. Trouve-le, puis connecte-toi."),
        steps={}, hints=L(["nmap -sT -p 9100-9200 127.0.0.1", "Then nc 127.0.0.1 PORT"], ["nmap -sT -p 9100-9200 127.0.0.1", "Puis nc 127.0.0.1 PORT"]))

    # ---- Level 2: programming and security basics --------------------------------------------------

    f = "MOBSEC{caesar_had_only_25_keys}"
    sh = lambda s, k: "".join(chr((ord(c) - b + k) % 26 + b) if c.isalpha() else c for c in s for b in [65 if c.isupper() else 97])
    write("crypto-03", "message.txt", sh(f, 7) + "\n")
    lab(id="crypto-03", title=L("Caesar's key", "La clé de César"), mode="semi-guided", level=2, skills=["crypto"], tools=[], minutes=8, flag=f,
        objective=L("message.txt is a Caesar cipher with an unknown shift (not 13). Try them all.", "message.txt est un chiffre de César avec un décalage inconnu (pas 13). Essaie-les tous."),
        steps={}, hints=L(["Only the letters move; MOBSEC shifted by k starts the message.",
                           "for k in $(seq 1 25); do python3 -c \"import sys;k=$k;print(k,''.join(chr((ord(c)-b-k)%26+b) if c.isalpha() else c for c in open('message.txt').read() for b in [65 if c.isupper() else 97]))\"; done"],
                          ["Seules les lettres bougent ; MOBSEC décalé de k commence le message.",
                           "Une boucle sur les 25 décalages possibles avec python3 suffit."]))

    f = "MOBSEC{xor_with_one_byte_is_weak}"
    write("crypto-04", "secret.bin", bytes(b ^ 0x5A for b in (f + "\n").encode()))
    write("crypto-04", "README.txt", "secret.bin was XOR-ed with a single byte. Flags start with MOBSEC.\n")
    lab(id="crypto-04", title=L("Single-byte XOR", "XOR sur un octet"), mode="semi-guided", level=2, skills=["crypto", "programming"], tools=["python3"], minutes=10, flag=f,
        objective=L("Recover secret.bin. The key is one byte: 256 possibilities.", "Retrouve secret.bin. La clé fait un octet : 256 possibilités."),
        steps={}, hints=L(["The first byte XOR 'M' gives the key.", "python3 -c \"d=open('secret.bin','rb').read();k=d[0]^ord('M');print(bytes(b^k for b in d))\""],
                          ["Le premier octet XOR 'M' donne la clé.", "python3 -c \"d=open('secret.bin','rb').read();k=d[0]^ord('M');print(bytes(b^k for b in d))\""]))

    pw = "sahara"
    salt = "x9Qe"
    write("crypto-05", "leak.txt", f"user: amina\nsalt: {salt}\nsha256(salt + password): {hashlib.sha256((salt + pw).encode()).hexdigest()}\n")
    write("crypto-05", "words.txt", "\n".join(WORDS) + "\n")
    lab(id="crypto-05", title=L("Salt is not enough", "Le sel ne suffit pas"), mode="unguided", level=2, skills=["crypto", "passwords", "programming"], tools=["python3"], minutes=12,
        flag=f"MOBSEC{{{pw}}}",
        objective=L("A salted SHA-256 leaked. Find the password with words.txt. The flag is MOBSEC{password}.",
                    "Une empreinte SHA-256 salée a fuité. Trouve le mot de passe avec words.txt. Le drapeau est MOBSEC{motdepasse}."),
        steps={}, hints=L([], []))

    f = "MOBSEC{scripts_beat_humans}"
    service("prog-01", 9003,
            "        import random, time\n"
            "        for i in range(30):\n"
            "            a, b = random.randint(100, 999), random.randint(100, 999)\n"
            "            self.wfile.write(f'{a} + {b} = ?\\n'.encode())\n"
            "            t = time.time()\n"
            "            line = self.rfile.readline().strip()\n"
            "            if time.time() - t > 2 or line != str(a + b).encode():\n"
            "                self.wfile.write(b'Too slow or wrong. Bye.\\n'); return\n"
            f"        self.wfile.write(b'{f}\\n')\n")
    write("prog-01", "solve_template.py", (
        "import socket\n"
        "s = socket.create_connection(('127.0.0.1', 9003))\n"
        "f = s.makefile('rw')\n"
        "while True:\n"
        "    line = f.readline()\n"
        "    print(line, end='')\n"
        "    if '?' not in line:\n"
        "        break\n"
        "    # TODO: compute the answer from line and send it with f.write(...); f.flush()\n"))
    lab(id="prog-01", title=L("Too fast for humans", "Trop rapide pour un humain"), mode="semi-guided", level=2, skills=["programming", "networking"], tools=["python3"],
        minutes=15, flag=f, port=9003,
        objective=L("The service on 127.0.0.1:9003 asks 30 additions, 2 seconds each. Write a script.",
                    "Le service sur 127.0.0.1:9003 pose 30 additions, 2 secondes chacune. Écris un script."),
        steps={}, hints=L(["Start from solve_template.py.", "a, b = line.split(' = ')[0].split(' + ')"], ["Pars de solve_template.py.", "a, b = line.split(' = ')[0].split(' + ')"]))

    pw = "mauritanie"
    h = subprocess.run(["openssl", "passwd", "-6", "-salt", "mobsecsalt", pw], capture_output=True, text=True, check=True).stdout.strip()
    write("pass-04", "shadow", f"root:*:20000:0:99999:7:::\nbrahim:{h}:20000:0:99999:7:::\n")
    write("pass-04", "words.txt", "\n".join(WORDS) + "\n")
    lab(id="pass-04", title=L("The shadow file", "Le fichier shadow"), mode="semi-guided", level=2, skills=["passwords", "linux"], tools=["john"], minutes=12,
        flag=f"MOBSEC{{{pw}}}",
        objective=L("A copy of /etc/shadow leaked. Crack brahim's password ($6$ = SHA-512 crypt). Flag: MOBSEC{password}.",
                    "Une copie de /etc/shadow a fuité. Casse le mot de passe de brahim ($6$ = SHA-512 crypt). Drapeau : MOBSEC{motdepasse}."),
        steps={}, hints=L(["john --format=sha512crypt --wordlist=words.txt shadow", "john --show --format=sha512crypt shadow"],
                          ["john --format=sha512crypt --wordlist=words.txt shadow", "john --show --format=sha512crypt shadow"]))

    # ---- Level 3: web ------------------------------------------------------------------------------

    f = "MOBSEC{view_source_always}"
    http_service("web-05", 8085, "    def do_GET(self):\n"
                 f"        self.send(200, '<html><body><h1>Welcome</h1><!-- TODO remove before prod: {f} --></body></html>')\n")
    lab(id="web-05", title=L("Read the source", "Lis le code source"), mode="guided", level=3, skills=["web"], tools=["python3", "curl"], minutes=5, flag=f, port=8085,
        objective=L("The page on 127.0.0.1:8085 shows only 'Welcome'. Its HTML says more.", "La page sur 127.0.0.1:8085 n'affiche que « Welcome ». Son HTML en dit plus."),
        steps=L(["Start the lab", "curl http://127.0.0.1:8085/"], ["Démarre le lab", "curl http://127.0.0.1:8085/"]),
        hints=L(["HTML comments <!-- … --> are not displayed, but they are sent."], ["Les commentaires HTML <!-- … --> ne s'affichent pas, mais ils sont envoyés."]))

    f = "MOBSEC{check_access_on_every_object}"
    http_service("web-06", 8086, "    def do_GET(self):\n"
                 "        import urllib.parse as u\n"
                 "        q = u.parse_qs(u.urlparse(self.path).query)\n"
                 "        i = q.get('id', ['5'])[0]\n"
                 f"        users = {{'0': 'admin (note: {f})', '5': 'you (guest)', '6': 'fatima', '7': 'omar'}}\n"
                 "        self.send(200, '<p>Profile ' + i + ': ' + users.get(i, 'not found') + '</p><p>Your profile: /profile?id=5</p>')\n")
    lab(id="web-06", title=L("Someone else's profile", "Le profil d'un autre"), mode="semi-guided", level=3, skills=["web"], tools=["python3", "curl"], minutes=8, flag=f, port=8086,
        objective=L("You are user 5 on 127.0.0.1:8086/profile?id=5. Can you read the other profiles?", "Tu es l'utilisateur 5 sur 127.0.0.1:8086/profile?id=5. Peux-tu lire les autres profils ?"),
        steps={}, hints=L(["Change the id. Which number would an administrator have?"], ["Change l'id. Quel numéro aurait un administrateur ?"]))

    f = "MOBSEC{parameterise_your_queries}"
    http_service("web-07", 8087,
                 "    def do_GET(self):\n"
                 "        self.send(200, '<form method=post action=/login>user <input name=user> password <input name=password type=password> <button>Login</button></form>')\n"
                 "    def do_POST(self):\n"
                 "        import sqlite3, urllib.parse as u\n"
                 "        n = int(self.headers.get('Content-Length', 0))\n"
                 "        p = u.parse_qs(self.rfile.read(n).decode())\n"
                 "        db = sqlite3.connect(':memory:')\n"
                 "        db.execute('create table users(name, password)')\n"
                 "        db.execute(\"insert into users values('admin', 'k8#Lq!92zP')\")\n"
                 "        q = \"select name from users where name = '\" + p.get('user', [''])[0] + \"' and password = '\" + p.get('password', [''])[0] + \"'\"\n"
                 "        try:\n"
                 "            row = db.execute(q).fetchone()\n"
                 "        except Exception as e:\n"
                 "            return self.send(500, 'SQL error: ' + str(e) + '<br>query: ' + q)\n"
                 f"        self.send(200, ('<h1>Welcome ' + row[0] + '</h1><p>{f}</p>') if row else 'Wrong user or password')\n")
    lab(id="web-07", title=L("SQL injection login", "Connexion par injection SQL"), mode="semi-guided", level=3, skills=["web", "sqli"], tools=["python3", "curl"], minutes=12, flag=f,
        port=8087,
        objective=L("Log in as admin on 127.0.0.1:8087 without knowing the password.", "Connecte-toi en admin sur 127.0.0.1:8087 sans connaître le mot de passe."),
        steps={}, hints=L(["Send a quote ' as the user and read the error: it shows the query.", "In SQL, -- starts a comment: everything after is ignored.",
                           "curl -d \"user=admin' --&password=x\" http://127.0.0.1:8087/login"],
                          ["Envoie une apostrophe ' comme utilisateur et lis l'erreur : elle montre la requête.", "En SQL, -- commence un commentaire : la suite est ignorée.",
                           "curl -d \"user=admin' --&password=x\" http://127.0.0.1:8087/login"]))

    f = "MOBSEC{never_pass_input_to_a_shell}"
    write("web-08", "flag.txt", f + "\n")
    http_service("web-08", 8088,
                 "    def do_GET(self):\n"
                 "        import subprocess, urllib.parse as u\n"
                 "        q = u.parse_qs(u.urlparse(self.path).query)\n"
                 "        if 'host' not in q:\n"
                 "            return self.send(200, 'Network checker. Usage: /check?host=127.0.0.1')\n"
                 "        out = subprocess.run('echo checking ' + q['host'][0] + ' && echo reachable', shell=True, capture_output=True, text=True, timeout=5)\n"
                 "        self.send(200, '<pre>' + out.stdout + out.stderr + '</pre>')\n")
    lab(id="web-08", title=L("Command injection", "Injection de commande"), mode="semi-guided", level=3, skills=["web"], tools=["python3", "curl"], minutes=12, flag=f, port=8088,
        objective=L("The 'network checker' on 127.0.0.1:8088 puts your input into a shell command. Read flag.txt through it.",
                    "Le « vérificateur réseau » sur 127.0.0.1:8088 met ton entrée dans une commande shell. Lis flag.txt à travers lui."),
        steps={}, hints=L(["In a shell, ; ends one command and starts another.", "Spaces in a URL are written %20: curl 'http://127.0.0.1:8088/check?host=x;cat%20flag.txt'"],
                          ["Dans un shell, ; termine une commande et en commence une autre.", "Les espaces dans une URL s'écrivent %20 : curl 'http://127.0.0.1:8088/check?host=x;cat%20flag.txt'"]))

    f = "MOBSEC{sign_your_tokens}"
    http_service("web-09", 8089,
                 "    def do_GET(self):\n"
                 "        import json\n"
                 "        c = self.headers.get('Cookie', '')\n"
                 "        tok = c.split('token=')[1].split(';')[0] if 'token=' in c else ''\n"
                 "        try:\n"
                 "            user = json.loads(base64.b64decode(tok))['user']\n"
                 "        except Exception:\n"
                 "            return self.send(200, 'Hello guest', [('Set-Cookie', 'token=' + base64.b64encode(b'{\"user\": \"guest\"}').decode())])\n"
                 f"        self.send(200, '<p>{f}</p>' if user == 'admin' else 'Hello ' + user + '. Only admin sees the secret.')\n")
    lab(id="web-09", title=L("Forge the token", "Forge le jeton"), mode="unguided", level=3, skills=["web", "crypto"], tools=["python3", "curl"], minutes=12, flag=f, port=8089,
        objective=L("127.0.0.1:8089 gives you a session token. Become admin.", "127.0.0.1:8089 te donne un jeton de session. Deviens admin."), steps={}, hints=L([], []))

    f = "MOBSEC{dot_dot_slash_escapes}"
    write("web-10", "secret/flag.txt", f + "\n")
    write("web-10", "public/report.txt", "Quarterly report: all good.\n")
    http_service("web-10", 8090,
                 "    def do_GET(self):\n"
                 "        import os, urllib.parse as u\n"
                 "        q = u.parse_qs(u.urlparse(self.path).query)\n"
                 "        name = q.get('file', [''])[0]\n"
                 "        if not name:\n"
                 "            return self.send(200, 'Downloads: /download?file=report.txt')\n"
                 "        try:\n"
                 "            self.send(200, open(os.path.join('public', name)).read())\n"
                 "        except OSError:\n"
                 "            self.send(404, 'no such file')\n")
    lab(id="web-10", title=L("Path traversal", "Traversée de répertoires"), mode="semi-guided", level=3, skills=["web"], tools=["python3", "curl"], minutes=10, flag=f, port=8090,
        objective=L("127.0.0.1:8090/download serves files from public/. The flag is in secret/flag.txt, next to it.",
                    "127.0.0.1:8090/download sert les fichiers de public/. Le drapeau est dans secret/flag.txt, à côté."),
        steps={}, hints=L(["../ means the parent folder."], ["../ veut dire le dossier parent."]))

    # ---- Level 4: network security -----------------------------------------------------------------

    scanner = "203.0.113.66"
    pk = [("10.0.0.20", "10.0.0.9", 50000 + i, 443, b"") for i in range(30)]
    pk += [(scanner, "10.0.0.9", 40000, port, b"") for port in range(1, 120)]
    pk += [("10.0.0.21", "10.0.0.9", 51000 + i, 80, b"GET / HTTP/1.1\r\n\r\n") for i in range(20)]
    random.Random(4).shuffle(pk)
    write("net-05", "traffic.pcap", pcap(pk))
    lab(id="net-05", title=L("Spot the scanner", "Repère le scanner"), mode="semi-guided", level=4, skills=["networking", "logs"], tools=["tcpdump"], minutes=10,
        flag=f"MOBSEC{{{scanner}}}",
        objective=L("One address in traffic.pcap touched over a hundred ports. The flag is MOBSEC{its IP}.",
                    "Une adresse de traffic.pcap a touché plus de cent ports. Le drapeau est MOBSEC{son IP}."),
        steps={}, hints=L(["tcpdump -r traffic.pcap -n | awk '{print $3}' | cut -d. -f1-4 | sort | uniq -c | sort -rn"],
                          ["tcpdump -r traffic.pcap -n | awk '{print $3}' | cut -d. -f1-4 | sort | uniq -c | sort -rn"]))

    f = "MOBSEC{reassemble_the_stream}"
    parts = ["USER alice\r\n", "PASS ", f[:9], f[9:18], f[18:], "\r\n", "RETR payroll.xlsx\r\n"]
    pk = [("10.0.0.5", "10.0.0.30", 52000, 21, p.encode()) for p in parts]
    pk.insert(1, ("10.0.0.30", "10.0.0.5", 21, 52000, b"331 Password required\r\n"))
    write("net-06", "ftp.pcap", pcap(pk))
    lab(id="net-06", title=L("Split password", "Mot de passe en morceaux"), mode="unguided", level=4, skills=["networking"], tools=["tcpdump"], minutes=12, flag=f,
        objective=L("An FTP login in ftp.pcap sent the password over several packets. Put it back together.",
                    "Une connexion FTP dans ftp.pcap a envoyé le mot de passe en plusieurs paquets. Recolle-le."), steps={}, hints=L([], []))

    # ---- Level 5: system security ------------------------------------------------------------------

    f = "MOBSEC{writable_root_scripts_are_doors}"
    write("sys-01", "etc/crontab", "# m h dom mon dow user command\n*/5 * * * * root /opt/scripts/backup.sh\n0 3 * * * root /opt/scripts/rotate.sh\n*/10 * * * * root /opt/scripts/health.sh\n")
    write("sys-01", "opt/scripts/backup.sh", "#!/bin/sh\ntar czf /var/backups/home.tgz /home\n", 0o755)
    write("sys-01", "opt/scripts/rotate.sh", f"#!/bin/sh\n# owner note: {f}\nfind /var/log -name '*.gz' -mtime +30 -delete\n", 0o777)
    write("sys-01", "opt/scripts/health.sh", "#!/bin/sh\nuptime > /tmp/health\n", 0o755)
    lab(id="sys-01", title=L("The writable cron job", "La tâche cron modifiable"), mode="guided", level=5, skills=["linux", "privesc"], tools=[], minutes=8, flag=f,
        perms=[["opt/scripts/rotate.sh", "777"]],
        objective=L("root runs three scripts from cron. One of them anyone can modify: that is a way to become root. Find it.",
                    "root lance trois scripts par cron. L'un d'eux est modifiable par tout le monde : c'est un moyen de devenir root. Trouve-le."),
        steps=L(["cd /root/labs/sys-01/files", "cat etc/crontab", "ls -l opt/scripts/", "find opt -perm -o+w -type f", "Read the writable one."],
                ["cd /root/labs/sys-01/files", "cat etc/crontab", "ls -l opt/scripts/", "find opt -perm -o+w -type f", "Lis celui qui est modifiable."]),
        hints=L(["rwxrwxrwx: the last rwx is 'everyone else'."], ["rwxrwxrwx : le dernier rwx, c'est « tous les autres »."]))

    f = "MOBSEC{history_remembers_passwords}"
    write("sys-02", "home/samir/.bash_history", "ls\ncd projects\ngit pull\nmysql -u samir -p" + f + " shop\nexit\nsudo apt update\nls -la\n")
    write("sys-02", "home/samir/notes.txt", "remember to clean up\n")
    lab(id="sys-02", title=L("What the shell remembers", "Ce dont le shell se souvient"), mode="semi-guided", level=5, skills=["linux", "privesc"], tools=[], minutes=5, flag=f,
        objective=L("Samir typed a database password on the command line once. Find it in his home folder.",
                    "Samir a tapé un jour un mot de passe de base de données en ligne de commande. Trouve-le dans son dossier."),
        steps={}, hints=L(["ls -la shows hidden files.", "Shells keep a history file."], ["ls -la montre les fichiers cachés.", "Les shells gardent un fichier d'historique."]))

    f = "MOBSEC{grep_configs_for_secrets}"
    rng = random.Random(11)
    for i in range(25):
        write("sys-03", f"srv/app{i % 5}/conf/settings_{i}.ini", f"[server]\nport={8000 + i}\nworkers={rng.randint(1, 8)}\nlog_level=info\n")
    write("sys-03", "srv/app3/conf/database.ini", f"[database]\nhost=127.0.0.1\nuser=shop\npassword={f}\n")
    lab(id="sys-03", title=L("Secrets in configs", "Secrets dans les configurations"), mode="semi-guided", level=5, skills=["linux", "privesc"], tools=[], minutes=8, flag=f,
        objective=L("26 configuration files in srv/. One holds a password in clear text.", "26 fichiers de configuration dans srv/. L'un contient un mot de passe en clair."),
        steps={}, hints=L(["grep -ri password srv/"], ["grep -ri password srv/"]))

    write("sys-04", "sudoers", "Defaults env_reset\nroot ALL=(ALL:ALL) ALL\n%admin ALL=(ALL) ALL\nkarim ALL=(root) NOPASSWD: /usr/bin/find\nnadia ALL=(root) /usr/bin/systemctl status *\n")
    write("sys-04", "README.txt", "karim may run one program as root without a password. That program can start a shell:\n"
                                  "  sudo find . -exec /bin/sh \\; -quit\nThe flag is MOBSEC{the program's name}.\n")
    lab(id="sys-04", title=L("Sudo rules", "Les règles sudo"), mode="guided", level=5, skills=["linux", "privesc"], tools=[], minutes=5, flag="MOBSEC{find}",
        objective=L("Read sudoers: which program can karim run as root without a password?", "Lis sudoers : quel programme karim peut-il lancer en root sans mot de passe ?"),
        steps=L(["cd /root/labs/sys-04/files", "grep karim sudoers"], ["cd /root/labs/sys-04/files", "grep karim sudoers"]),
        hints=L(["NOPASSWD: lists what runs without a password."], ["NOPASSWD: liste ce qui tourne sans mot de passe."]))

    # ---- Level 6: forensics and SOC ----------------------------------------------------------------

    rng = random.Random(12)
    rows = []
    for i in range(200):
        rows.append(f"Dec 14 0{rng.randint(1, 9)}:{rng.randint(10, 59)}:{rng.randint(10, 59)} srv sshd[{1000 + i}]: Failed password for invalid user "
                    f"{rng.choice(['test', 'oracle', 'pi', 'ubuntu'])} from 198.51.100.{rng.randint(2, 40)} port {rng.randint(30000, 60000)} ssh2")
    for i in range(80):
        rows.append(f"Dec 14 10:{i % 60:02d}:{rng.randint(10, 59)} srv sshd[{3000 + i}]: Failed password for deploy from 192.0.2.200 port {40000 + i} ssh2")
    rows.append("Dec 14 11:02:41 srv sshd[3999]: Accepted password for deploy from 192.0.2.200 port 41000 ssh2")
    rng.shuffle(rows)
    write("logs-03", "auth.log", "\n".join(rows) + "\n")
    lab(id="logs-03", title=L("The brute force that worked", "La force brute qui a réussi"), mode="semi-guided", level=6, skills=["logs"], tools=[], minutes=10,
        flag="MOBSEC{192.0.2.200_deploy}",
        objective=L("auth.log is full of failed logins. One attacker finally got in. The flag is MOBSEC{ip_user}.",
                    "auth.log est plein d'échecs de connexion. Un attaquant a fini par entrer. Le drapeau est MOBSEC{ip_utilisateur}."),
        steps={}, hints=L(["grep Accepted auth.log"], ["grep Accepted auth.log"]))

    f = "MOBSEC{documents_are_zip_files}"
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("[Content_Types].xml", "<Types/>")
        z.writestr("word/document.xml", "<w:document><w:body><w:p><w:t>Meeting notes</w:t></w:p></w:body></w:document>")
        z.writestr("word/media/comment_backup.txt", f + "\n")
    write("forensics-03", "notes.docx", buf.getvalue())
    lab(id="forensics-03", title=L("Inside the Word file", "Dans le fichier Word"), mode="semi-guided", level=6, skills=["forensics"], tools=["unzip"], minutes=8, flag=f,
        objective=L("notes.docx looks like a plain meeting note. Look inside the file itself.", "notes.docx ressemble à une simple note de réunion. Regarde à l'intérieur du fichier."),
        steps={}, hints=L(["A .docx is a zip: unzip -l notes.docx"], ["Un .docx est un zip : unzip -l notes.docx"]))

    f = "MOBSEC{data_after_the_end}"
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("plans.txt", f + "\n")
    write("forensics-04", "cat.png", g["png_with_text"]("Author", "a cat lover") + buf.getvalue())
    lab(id="forensics-04", title=L("More than a picture", "Plus qu'une image"), mode="unguided", level=6, skills=["forensics"], tools=["unzip", "xxd"], minutes=10, flag=f,
        objective=L("cat.png is bigger than such a tiny image should be.", "cat.png est plus gros qu'une si petite image ne devrait l'être."), steps={}, hints=L([], []))

    web = []
    rng = random.Random(13)
    for i in range(150):
        web.append(f"192.0.2.{rng.randint(2, 50)} - - [14/Dec/2026:09:{rng.randint(10, 59)}:{rng.randint(10, 59)} +0000] \"GET /{rng.choice(['', 'shop', 'cart'])} HTTP/1.1\" 200 512")
    web.append("203.0.113.9 - - [14/Dec/2026:09:41:07 +0000] \"GET /upload.php HTTP/1.1\" 200 210")
    web.append("203.0.113.9 - - [14/Dec/2026:09:42:15 +0000] \"POST /upload.php HTTP/1.1\" 200 98")
    web.append("203.0.113.9 - - [14/Dec/2026:09:43:02 +0000] \"GET /uploads/shell.php?cmd=id HTTP/1.1\" 200 54")
    web.sort(key=lambda r: r.split("[")[1])
    write("soc-01", "access.log", "\n".join(web) + "\n")
    write("soc-01", "README.txt", "An attacker uploaded a web shell, then ran a command with it.\nThe flag is MOBSEC{HH:MM:SS} of the first command run through the shell.\n")
    lab(id="soc-01", title=L("Build the timeline", "Reconstitue la chronologie"), mode="semi-guided", level=6, skills=["logs", "web"], tools=[], minutes=10, flag="MOBSEC{09:43:02}",
        objective=L("Find when the attacker's web shell ran its first command.", "Trouve quand le web shell de l'attaquant a exécuté sa première commande."),
        steps={}, hints=L(["Look for upload, then for a request with cmd=."], ["Cherche upload, puis une requête avec cmd=."]))

    # ---- Level 7: advanced -------------------------------------------------------------------------

    f = "MOBSEC{read_the_checker}"
    key = [(ord(c) ^ 0x21) + i for i, c in enumerate(f[::-1])]
    write("adv-01", "checker.py", (
        "import sys\n"
        f"K = {key}\n"
        "def ok(s):\n"
        "    s = s[::-1]\n"
        "    return len(s) == len(K) and all((ord(c) ^ 0x21) + i == K[i] for i, c in enumerate(s))\n"
        "print('Correct!' if ok(sys.argv[1] if len(sys.argv) > 1 else input('password: ')) else 'Nope.')\n"))
    lab(id="adv-01", title=L("Reverse the checker", "Inverse le vérificateur"), mode="unguided", level=7, skills=["reversing", "programming"], tools=["python3"], minutes=20, flag=f,
        objective=L("checker.py accepts exactly one password, which is the flag. Read the code and undo it.",
                    "checker.py n'accepte qu'un mot de passe, qui est le drapeau. Lis le code et inverse-le."), steps={}, hints=L([], []))

    f = "MOBSEC{least_significant_bits}"
    bits = "".join(f"{b:08b}" for b in (f + "\0").encode())
    w, hgt = 64, 32
    px = bytearray(random.Random(14).getrandbits(8) for _ in range(w * hgt * 3))
    for i, bit in enumerate(bits):
        px[i] = (px[i] & 0xFE) | int(bit)
    write("adv-02", "image.ppm", f"P6\n{w} {hgt}\n255\n".encode() + bytes(px))
    lab(id="adv-02", title=L("Hidden in the pixels", "Caché dans les pixels"), mode="unguided", level=7, skills=["forensics", "programming"], tools=["python3"], minutes=20, flag=f,
        objective=L("image.ppm hides a message in the lowest bit of each colour byte, 8 bits per character, ending with a zero byte.",
                    "image.ppm cache un message dans le bit de poids faible de chaque octet de couleur, 8 bits par caractère, terminé par un octet nul."),
        steps={}, hints=L(["The pixel bytes start after the 3-line header."], ["Les octets des pixels commencent après l'en-tête de 3 lignes."]))

    f = "MOBSEC{chain_small_bugs}"
    creds = base64.b64encode(b"ops:Ch1ngu3tt1!").decode()
    http_service("adv-03", 8091,
                 "    def do_GET(self):\n"
                 "        p = self.path\n"
                 "        if p == '/robots.txt':\n"
                 "            return self.send(200, 'User-agent: *\\nDisallow: /old/')\n"
                 "        if p == '/old/':\n"
                 "            return self.send(200, '<a href=creds.bak>creds.bak</a>')\n"
                 "        if p == '/old/creds.bak':\n"
                 f"            return self.send(200, '{creds}')\n"
                 "        if p == '/admin':\n"
                 "            a = self.headers.get('Authorization', '')\n"
                 f"            if a != 'Basic ' + '{creds}':\n"
                 "                return self.send(401, 'login', [('WWW-Authenticate', 'Basic realm=ops')])\n"
                 "            if 'level=admin' not in self.headers.get('Cookie', ''):\n"
                 "                return self.send(200, 'Hello ops. Admin tools need level=admin.', [('Set-Cookie', 'level=ops')])\n"
                 f"            return self.send(200, '<p>{f}</p>')\n"
                 "        self.send(200, '<h1>Ops portal</h1><p>Staff only: /admin</p>')\n")
    lab(id="adv-03", title=L("Chain the bugs", "Enchaîne les failles"), mode="unguided", level=7, skills=["web"], tools=["python3", "curl"], minutes=25, flag=f, port=8091,
        objective=L("The ops portal on 127.0.0.1:8091 has several small mistakes. Together they open /admin.",
                    "Le portail ops sur 127.0.0.1:8091 a plusieurs petites erreurs. Ensemble, elles ouvrent /admin."), steps={}, hints=L([], []))
