#!/usr/bin/env python3
"""Solves every lab like a student would, with the real tools, and checks the answer against the
flag hash in labs.json. Run on a Linux machine with the lab tools installed (the same ones the
toolbox installs in the app): john, hydra, ffuf, tcpdump, unzip, curl, python3.

    python3 verify_labs.py
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CAT = json.load(open(os.path.join(HERE, "..", "app", "assets", "mobsec", "labs.json")))["labs"]

# Each solver runs in the lab's files/ folder and prints something containing the flag.
SOLVE = {
    "linux-01": "find . -name '.*' -type f -exec cat {} \;",
    "linux-02": "chmod 000 flag.txt && (cat flag.txt 2>/dev/null || true) && chmod u+r flag.txt && cat flag.txt",
    "linux-03": "grep -rh MOBSEC notes/ | grep -o 'MOBSEC{[^}]*}'",
    "linux-04": "echo \"MOBSEC{$(grep ERROR app.log | wc -l)}\"",
    "linux-05": "tar xf package.tar && tar xzf middle.tar.gz && unzip -o -q inner.zip && cat flag.txt",
    "linux-06": "sleep 1; ps -eo args | grep python3 | grep -v grep | grep -o 'MOBSEC{[a-z_]*}'",
    "crypto-01": "base64 -d message.txt | xxd -r -p | tr 'A-Za-z' 'N-ZA-Mn-za-m'",
    "crypto-02": "h=$(grep -o '[0-9a-f]\\{64\\}' README.txt); f=$(sha256sum backups/* | grep $h | awk '{print $2}'); grep MOBSEC $f",
    "logs-01": "grep Accepted auth.log | grep ' 03:' | awk '{print \"MOBSEC{\" $9 \"_\" $11 \"}\"}'",
    "logs-02": "grep -i 'union' access.log | awk '{print \"MOBSEC{\" $1 \"}\"}'",
    "pass-01": "cp hash.txt /tmp/h.txt; john --format=raw-md5 --wordlist=words.txt /tmp/h.txt >/dev/null 2>&1; echo \"MOBSEC{$(john --show --format=raw-md5 /tmp/h.txt | head -1 | cut -d: -f2)}\"",
    "pass-02": "sleep 1; pw=$(hydra -l admin -P words.txt -s 8081 127.0.0.1 http-get / 2>/dev/null | grep -o 'password: [^ ]*' | cut -d' ' -f2); curl -s -u admin:$pw http://127.0.0.1:8081/",
    "pass-03": "for w in $(cat words.txt); do unzip -o -q -P \"$w\" secret.zip 2>/dev/null && break; done; cat flag.txt",
    "web-01": "sleep 1; curl -s http://127.0.0.1:8080/robots.txt | grep Disallow | awk '{print $2}' | xargs -I{} curl -s http://127.0.0.1:8080{}",
    "web-02": "sleep 1; d=$(ffuf -s -u http://127.0.0.1:8082/FUZZ/ -w paths.txt -mc 200 2>/dev/null | head -1); curl -s http://127.0.0.1:8082/$d/",
    "web-03": "sleep 1; curl -si http://127.0.0.1:8083/",
    "web-04": "sleep 1; curl -s -b 'role=admin' http://127.0.0.1:8084/",
    "net-01": "sleep 1; printf 'HELLO\\n' | nc -w 2 127.0.0.1 9001",
    "net-02": "tcpdump -r capture.pcap -A 2>/dev/null | grep -o 'password=MOBSEC{[^}]*}' | cut -d= -f2",
    "forensics-01": "strings holiday.png | grep -o 'MOBSEC{[^}]*}'",
    "forensics-02": "file report.pdf; unzip -o -q report.pdf && cat notes.txt",
}

ok = 0
for lab in CAT:
    d = tempfile.mkdtemp()
    with tarfile.open(os.path.join(HERE, "..", "app", "assets", "mobsec", lab["archive"])) as t:
        t.extractall(d, filter="tar")
    root = os.path.join(d, lab["id"])
    pid = None
    if os.path.exists(os.path.join(root, "start.sh")):
        subprocess.run(["sh", os.path.join(root, "start.sh")], check=True)
        time.sleep(0.5)
        pid = open(os.path.join(root, "server.pid")).read().strip()
    try:
        out = subprocess.run(["sh", "-c", SOLVE[lab["id"]]], cwd=os.path.join(root, "files"), capture_output=True, text=True, timeout=120).stdout
    finally:
        if pid:
            subprocess.run(["kill", pid])
    flags = re.findall(r"MOBSEC\{[^}]*\}", out)
    good = any(hashlib.sha256(f.encode()).hexdigest() == lab["flag_sha256"] for f in flags)
    ok += good
    print(f"{'PASS' if good else 'FAIL'}  {lab['id']:13} {flags[:1]}")
    shutil.rmtree(d)
print(f"{ok}/{len(CAT)} labs solved")
