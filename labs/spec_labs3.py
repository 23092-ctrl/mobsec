#!/usr/bin/env python3
"""Guided first steps for specializations whose beginner stage only had semi-guided practice:
logs-g1 (reading an authentication log, for SOC and log analysis) and fx-g1 (identifying files
by their content, for forensics). Static, synthetic files; deterministic archives.

    python3 labs/spec_labs3.py && python3 labs/cases.py
"""
import gzip
import hashlib
import json
import os
import shutil
import struct
import tarfile
import zlib

import evolution_labs as ev

IDS = ("logs-g1", "fx-g1")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


def first_log():
    lines = ["Dec 14 08:01:12 web sshd[101]: Accepted publickey for amina from 192.0.2.10 port 50010 ssh2",
             "Dec 14 08:15:40 web sshd[115]: Failed password for bilal from 192.0.2.31 port 50122 ssh2",
             "Dec 14 08:15:52 web sshd[116]: Accepted password for bilal from 192.0.2.31 port 50123 ssh2",
             "Dec 14 09:02:03 web CRON[130]: (root) CMD (/usr/local/bin/rotate-logs)"]
    lines += [f"Dec 14 10:{i:02d}:{(i * 7) % 60:02d} web sshd[{200 + i}]: Failed password for root from 198.51.100.9 port {41000 + i} ssh2" for i in range(12)]
    lines += ["Dec 14 10:12:30 web sshd[214]: Connection closed by 198.51.100.9 port 41012 [preauth]",
              "Dec 14 11:40:00 web sshd[300]: Accepted publickey for chloe from 192.0.2.44 port 50555 ssh2"]
    ev.write("logs-g1", "auth.log", "\n".join(lines) + "\n")
    ev.write("logs-g1", "README.txt", "A short authentication log from a web server (synthetic). Which address failed the most, and did it ever\n"
                                      "get in? Flag: MOBSEC{<address>_<yes or no>}.\n")
    ev.lab(id="logs-g1", title=T("First look at a log", "Premier regard sur un journal"), mode="guided", level=1, skills=["logs", "linux"], tools=[], minutes=10,
           domain="logs", env="files", concepts=["log_line_anatomy", "grep", "counting"],
           objective=T("Read the parts of a log line, filter by keyword, count by address, and check for a success.",
                       "Lis les parties d'une ligne de journal, filtre par mot-clé, compte par adresse et cherche une réussite."),
           steps=T(["cd /root/labs/logs-g1/files && head -3 auth.log: date, host, program, message", "grep Failed auth.log", "grep Failed auth.log | grep -o 'from [0-9.]*' | sort | uniq -c",
                    "grep Accepted auth.log: is the top address there? Answer yes or no"],
                   ["cd /root/labs/logs-g1/files && head -3 auth.log : date, machine, programme, message", "grep Failed auth.log", "grep Failed auth.log | grep -o 'from [0-9.]*' | sort | uniq -c",
                    "grep Accepted auth.log : l'adresse en tête y est-elle ? Réponds yes ou no"]),
           hints=T(["Each line: when, which machine, which program, what happened.", "uniq -c counts identical lines that are next to each other: sort first.", "Look for the same address in an Accepted line."],
                   ["Chaque ligne : quand, quelle machine, quel programme, quoi.", "uniq -c compte les lignes identiques voisines : trie d'abord.", "Cherche la même adresse dans une ligne Accepted."]),
           solution=T("Lines have a timestamp, the host (web), the program (sshd, CRON) and a message. 198.51.100.9 failed 12 times for root in about twelve minutes and the connection was closed before authentication; it never appears in an Accepted line, so it did not get in. bilal's single failure followed by success is a person mistyping. Next step in a real SOC: block or rate-limit the address and check other servers.",
                      "Les lignes ont une date, la machine (web), le programme (sshd, CRON) et un message. 198.51.100.9 a échoué 12 fois pour root en une douzaine de minutes et la connexion a été fermée avant authentification ; elle n'apparaît dans aucune ligne Accepted : pas entrée. L'échec unique puis la réussite de bilal, c'est une faute de frappe."),
           flag="MOBSEC{198.51.100.9_no}")


def png(text):
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + bytes([200] * 8) for _ in range(8))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 8, 8, 8, 0, 0, 0, 0)) + chunk(b"tEXt", b"Comment\x00" + text.encode()) + \
        chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def file_types():
    ev.write("fx-g1", "evidence/holiday.jpg", png("beach"))
    ev.write("fx-g1", "evidence/notes.txt", b"%PDF-1.4\n% synthetic minimal pdf header for the exercise\n")
    ev.write("fx-g1", "evidence/contract.pdf", ev.zip_bytes([("word/document.xml", b"<w:document>invoice</w:document>")]))
    ev.write("fx-g1", "evidence/readme.md", "# just text\n")
    ev.write("fx-g1", "signatures.txt", "89 50 4E 47  .PNG   PNG image\n25 50 44 46  %PDF   PDF document\n50 4B 03 04  PK..   zip archive (also docx, xlsx, apk)\nFF D8 FF     ...    JPEG image\n")
    ev.write("fx-g1", "README.txt", "Four files in evidence/ (synthetic). Three of them lie about their type. Which one is really a zip?\n"
                                    "Flag: MOBSEC{<file name>}.\n")
    ev.lab(id="fx-g1", title=T("What kind of file is this?", "Quel genre de fichier est-ce ?"), mode="guided", level=2, skills=["forensics", "linux"], tools=["xxd"], minutes=10,
           domain="forensics", env="files", concepts=["magic_bytes", "file_command", "extension_vs_content"],
           objective=T("Identify files by their first bytes and the file command, not by their names.", "Identifie des fichiers par leurs premiers octets et la commande file, pas par leur nom."),
           steps=T(["cd /root/labs/fx-g1/files && cat signatures.txt", "file evidence/*", "xxd evidence/contract.pdf | head -1: compare with signatures.txt", "Which file's content is a zip?"],
                   ["cd /root/labs/fx-g1/files && cat signatures.txt", "file evidence/*", "xxd evidence/contract.pdf | head -1 : compare avec signatures.txt", "Quel fichier est en réalité un zip ?"]),
           hints=T(["The name is a label anyone can change; the first bytes are the content.", "file reads the first bytes for you.", "PK at the start means zip."],
                   ["Le nom est une étiquette que tout le monde peut changer ; les premiers octets sont le contenu.", "file lit les premiers octets pour toi.", "PK au début veut dire zip."]),
           solution=T("holiday.jpg starts with 89 50 4E 47: a PNG, not a JPEG. notes.txt starts with %PDF: a PDF. contract.pdf starts with PK: a zip, and inside is word/document.xml, so it is a Word document. readme.md is plain text, as named. Investigators identify by content (file, xxd), keep the original name in their notes, and open each file with the tool for its real format.",
                      "holiday.jpg commence par 89 50 4E 47 : un PNG, pas un JPEG. notes.txt commence par %PDF : un PDF. contract.pdf commence par PK : un zip, contenant word/document.xml, donc un document Word. readme.md est bien du texte. Les enquêteurs identifient par le contenu (file, xxd), notent le nom d'origine et ouvrent chaque fichier avec l'outil de son vrai format."),
           flag="MOBSEC{contract.pdf}")


def main():
    for d in IDS:
        shutil.rmtree(os.path.join(ev.OUT, d), ignore_errors=True)
    first_log(); file_types()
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
    print(f"{len(ev.NEW)} guided labs; catalogue: {len(labs)} labs")


if __name__ == "__main__":
    main()
