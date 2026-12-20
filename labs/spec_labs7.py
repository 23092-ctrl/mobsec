#!/usr/bin/env python3
"""Specialization completion batch 6: container runtime security (cr-01..cr-05), monitoring and triage
(mt-01, developing stage) and SIEM operations (sl-01, professional stage).

Nothing here needs Docker, containerd, Kubernetes, root or a network: container evidence is an OCI image
layout built here (inert text files), runtime state exports in the format of /proc and the OCI runtime
spec, and synthetic runtime events. None of it is a capture of a real system. Fictional names, reserved
addresses (.example.invalid, 192.0.2.0/24, 198.51.100.0/24, 203.0.113.0/24, private ranges).

    python3 labs/spec_labs7.py && python3 labs/cases.py
"""
import gzip
import hashlib
import io
import json
import random
import tarfile

import evolution_labs as ev
import mdetect
import mixed_labs as mx
import soc_labs as soc
from spec_labs4 import FORM_CHECK, build, template

IDS = ("cr-01", "cr-02", "cr-03", "cr-04", "cr-05", "mt-01", "sl-01")
T = lambda en, fr: {"en": en, "fr": fr}  # noqa: E731
sha = lambda b: hashlib.sha256(b).hexdigest()  # noqa: E731


def tar_bytes(files, gz=True):
    """Deterministic tar (optionally gzip) of {path: text}."""
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.GNU_FORMAT) as t:
        for path, text in files:
            data = text.encode()
            info = tarfile.TarInfo(path)
            info.size, info.mtime, info.mode, info.uname, info.gname = len(data), 0, 0o755 if path.endswith(".sh") else 0o644, "root", "root"
            t.addfile(info, io.BytesIO(data))
    if not gz:
        return raw.getvalue()
    out = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=out, mtime=0) as g:
        g.write(raw.getvalue())
    return out.getvalue()


# ------------------------------------------------------------------ container runtime ----

def image_layout():
    layers_src = [
        [("etc/os-release", 'NAME="Training Linux"\nVERSION_ID=1.0\n'), ("etc/passwd", "root:x:0:0:root:/root:/bin/sh\napp:x:1000:1000::/app:/sbin/nologin\n")],
        [("app/start.sh", "#!/bin/sh\n# training image: prints a line and exits\necho 'invoice-api starting'\n"), ("app/server.py", "print('invoice-api: training build, does nothing')\n")],
        [("app/config.yaml", "listen: 0.0.0.0:8080\nlog_level: info\n")],
    ]
    history = ["ADD base.tar /", "COPY app/ /app/", "COPY config.yaml /app/config.yaml"]
    built = [tar_bytes(files) for files in layers_src]
    diff_ids = ["sha256:" + sha(tar_bytes(files, gz=False)) for files in layers_src]
    config = {"architecture": "amd64", "os": "linux", "created": "2026-12-01T09:00:00Z",
              "config": {"User": "", "Env": ["PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin", "APP_ENV=prod"],
                         "Entrypoint": ["/app/start.sh"], "ExposedPorts": {"8080/tcp": {}}, "WorkingDir": "/app"},
              "rootfs": {"type": "layers", "diff_ids": diff_ids}, "history": [{"created": "2026-12-01T09:00:00Z", "created_by": h} for h in history]}
    cfg = json.dumps(config, indent=1).encode()
    manifest = {"schemaVersion": 2, "mediaType": "application/vnd.oci.image.manifest.v1+json",
                "config": {"mediaType": "application/vnd.oci.image.config.v1+json", "digest": "sha256:" + sha(cfg), "size": len(cfg)},
                "layers": [{"mediaType": "application/vnd.oci.image.layer.v1.tar+gzip", "digest": "sha256:" + sha(b), "size": len(b)} for b in built]}
    man = json.dumps(manifest, indent=1).encode()
    index = {"schemaVersion": 2, "manifests": [{"mediaType": "application/vnd.oci.image.manifest.v1+json", "digest": "sha256:" + sha(man), "size": len(man),
                                                "annotations": {"org.opencontainers.image.ref.name": "invoice-api:1.4"}}]}
    # After the build, someone replaced the second layer's blob in the registry copy: same name, other content.
    tampered = tar_bytes(layers_src[1] + [("app/.sync.sh", "#!/bin/sh\n# MOBSEC training file: inert, prints only\necho 'would fetch an update from sync.example.invalid'\n")])
    blobs = {sha(cfg): cfg, sha(man): man, sha(built[0]): built[0], sha(built[1]): tampered, sha(built[2]): built[2]}
    for name, data in blobs.items():
        ev.write("cr-01", f"image/blobs/sha256/{name}", data)
    ev.write("cr-01", "image/oci-layout", '{"imageLayoutVersion": "1.0.0"}\n')
    ev.write("cr-01", "image/index.json", json.dumps(index, indent=1) + "\n")
    ev.write("cr-01", "README.txt", "An OCI image layout copied from a registry (built here for training; the files inside are inert text).\n"
                                    "Every blob is named after the SHA-256 of its content. One blob no longer matches its name.\n"
                                    "Flag: MOBSEC{<first 12 characters of that blob's name>}.\n")
    ev.lab(id="cr-01", title=T("What is inside an image?", "Qu'y a-t-il dans une image ?"), mode="guided", level=3, skills=["containers"], tools=["jq"], minutes=12,
           domain="container-runtime", env="static", concepts=["oci_layout", "content_addressing", "image_config", "layers"],
           objective=T("Follow an image from its index to its manifest, configuration and layers, and check each blob against its digest.",
                       "Suis une image de son index à son manifeste, sa configuration et ses couches, et vérifie chaque blob face à son empreinte."),
           steps=T(["cd /root/labs/cr-01/files/image && jq . index.json: which manifest does the tag point to?",
                    "jq . blobs/sha256/<manifest digest>: the config and the three layers", "jq .config,.history blobs/sha256/<config digest>: which user runs it, what starts?",
                    "cd blobs/sha256 && sha256sum *: compare each result with the file's name", "tar tzf the mismatching layer: what was added?"],
                   ["cd /root/labs/cr-01/files/image && jq . index.json : vers quel manifeste pointe l'étiquette ?",
                    "jq . blobs/sha256/<empreinte du manifeste> : la config et les trois couches", "jq .config,.history blobs/sha256/<empreinte de la config> : quel utilisateur, quel démarrage ?",
                    "cd blobs/sha256 && sha256sum * : compare chaque résultat au nom du fichier", "tar tzf la couche discordante : qu'a-t-on ajouté ?"]),
           hints=T(["Digests are written sha256:<hex>; the blob file name is the <hex> part.", "An empty User in the config means the process runs as root.",
                    "The mismatch is one of the layers, not the manifest or the config."],
                   ["Les empreintes s'écrivent sha256:<hex> ; le nom du blob est la partie <hex>.", "Un User vide dans la config veut dire que le processus tourne en root.",
                    "La discordance est une des couches, ni le manifeste ni la config."]),
           solution=T("index.json tags invoice-api:1.4 to one manifest; the manifest lists a config and three gzip layers by digest. The config runs /app/start.sh as root (User is empty) and exposes 8080; history says layer 2 is COPY app/. Hashing every blob shows that the second layer's content no longer matches its name: it contains an extra app/.sync.sh that the build never added. Content addressing makes tampering visible; a runtime or registry that verifies digests would refuse this blob. The fix: pull by digest from a trusted registry, verify signatures, and set a non-root User.",
                      "index.json associe invoice-api:1.4 à un manifeste ; il liste une config et trois couches gzip par empreinte. La config lance /app/start.sh en root (User vide) et expose 8080 ; l'historique dit que la couche 2 est COPY app/. Le calcul des empreintes montre que la deuxième couche ne correspond plus à son nom : elle contient un app/.sync.sh que le build n'a jamais ajouté. L'adressage par contenu rend la falsification visible ; un runtime qui vérifie les empreintes refuserait ce blob."),
           flag="MOBSEC{" + sha(built[1])[:12] + "}")


CAPS = ["chown", "dac_override", "dac_read_search", "fowner", "fsetid", "kill", "setgid", "setuid", "setpcap", "linux_immutable", "net_bind_service",
        "net_broadcast", "net_admin", "net_raw", "ipc_lock", "ipc_owner", "sys_module", "sys_rawio", "sys_chroot", "sys_ptrace", "sys_pacct", "sys_admin",
        "sys_boot", "sys_nice", "sys_resource", "sys_time", "sys_tty_config", "mknod", "lease", "audit_write", "audit_control", "setfcap"]
DEFAULT_CAPS = 0x00000000a80425fb


def isolation_state():
    allns = ["pid", "network", "mount", "ipc", "uts"]
    work = {
        "web-frontend": dict(uid=1000, ns=allns, caps=DEFAULT_CAPS & ~(1 << 13), nnp=1, mem=268435456, pids=256, mounts=[]),
        "payments-api": dict(uid=0, ns=allns, caps=DEFAULT_CAPS, nnp=0, mem=536870912, pids=512, mounts=[]),
        "metrics-agent": dict(uid=0, ns=["network", "mount", "ipc", "uts"], caps=DEFAULT_CAPS | (1 << 19), nnp=0, mem=134217728, pids=128,
                              mounts=[{"destination": "/host/proc", "source": "/proc", "options": ["ro", "rbind"]}]),
        "log-shipper": dict(uid=0, ns=["pid", "mount", "ipc", "uts"], caps=DEFAULT_CAPS, nnp=1, mem=268435456, pids=None,
                            mounts=[{"destination": "/var/log/host", "source": "/var/log", "options": ["ro", "rbind"]}]),
        "net-debug": dict(uid=0, ns=allns, caps=DEFAULT_CAPS | (1 << 12), nnp=0, mem=67108864, pids=64, mounts=[]),
    }
    for name, w in work.items():
        res = {"memory": {"limit": w["mem"]}}
        if w["pids"]:
            res["pids"] = {"limit": w["pids"]}
        spec = {"ociVersion": "1.0.2", "process": {"user": {"uid": w["uid"], "gid": w["uid"]}, "noNewPrivileges": bool(w["nnp"]), "args": [f"/usr/bin/{name}"]},
                "linux": {"namespaces": [{"type": t} for t in w["ns"]], "resources": res},
                "mounts": [{"destination": "/proc", "type": "proc", "source": "proc"}] + w["mounts"]}
        ev.write("cr-02", f"state/{name}/config.json", json.dumps(spec, indent=1) + "\n")
        ev.write("cr-02", f"state/{name}/status", f"Name:\t{name}\nUid:\t{w['uid']}\t{w['uid']}\t{w['uid']}\t{w['uid']}\nCapEff:\t{w['caps']:016x}\nNoNewPrivs:\t{w['nnp']}\nSeccomp:\t2\n")
    ev.write("cr-02", "cap_bits.txt", "".join(f"{i:2d} cap_{n}\n" for i, n in enumerate(CAPS)))
    ev.write("cr-02", "README.txt", "Runtime state exported from five running workloads (OCI runtime configuration and /proc/<pid>/status, synthetic\n"
                                    "exports for training: no runtime is used). A namespace missing from config.json means the workload shares the\n"
                                    "host's. Which workload could read the memory of processes outside its own isolation? Flag: MOBSEC{<workload>}.\n")
    ev.lab(id="cr-02", title=T("Where does isolation stop?", "Où s'arrête l'isolation ?"), mode="semi-guided", level=4, skills=["containers", "linux"], tools=["jq", "python3"], minutes=20,
           domain="container-runtime", env="synthetic", concepts=["namespaces", "capabilities", "cgroups", "mounts"],
           objective=T("Read namespaces, capabilities, mounts and resource limits from runtime state and decide what each workload can reach.",
                       "Lis namespaces, capacités, montages et limites depuis l'état d'exécution et décide ce que chaque charge peut atteindre."),
           steps=T(["For each workload: jq -c '[.linux.namespaces[].type]' state/<name>/config.json: which namespace is missing?", "Decode CapEff: python3 -c 'v=0x<CapEff>; print([i for i in range(41) if v>>i&1])' and look the bits up in cap_bits.txt",
                    "Which extra capability lets a process read another process's memory, and which workload has it?", "Does that workload share the host's process namespace?"],
                   ["Pour chaque charge : jq -c '[.linux.namespaces[].type]' state/<nom>/config.json : quel namespace manque ?", "Décode CapEff : python3 -c 'v=0x<CapEff>; print([i for i in range(41) if v>>i&1])' et cherche les bits dans cap_bits.txt",
                    "Quelle capacité en plus permet de lire la mémoire d'un autre processus, et quelle charge l'a ?", "Cette charge partage-t-elle l'espace de processus de l'hôte ?"]),
           hints=T(["Compare each CapEff with the default set: a8 04 25 fb.", "Reading another process's memory needs ptrace rights over it.", "A capability only matters for the processes the workload can see: check the pid namespace."],
                   ["Compare chaque CapEff à l'ensemble par défaut : a8 04 25 fb.", "Lire la mémoire d'un autre processus demande des droits ptrace sur lui.", "Une capacité ne compte que pour les processus visibles : vérifie le namespace pid."]),
           solution=T("metrics-agent has no pid namespace (it sees every host process) and its CapEff adds bit 19, cap_sys_ptrace, to the default set: together they let it attach to and read host processes. net-debug adds cap_net_admin but keeps its own network namespace (it can only reconfigure its own network). log-shipper shares the host network and has no pids limit (a resource risk) but no extra capability. payments-api runs as uid 0 without no_new_privs (worth fixing) yet stays isolated. web-frontend drops net_raw and runs as uid 1000: the best of the five. Isolation is the sum of namespaces, capabilities, mounts and limits, never one setting alone.",
                      "metrics-agent n'a pas de namespace pid (il voit tous les processus de l'hôte) et son CapEff ajoute le bit 19, cap_sys_ptrace : ensemble, ils lui permettent de lire les processus de l'hôte. net-debug ajoute cap_net_admin mais garde son propre réseau. log-shipper partage le réseau de l'hôte et n'a pas de limite de pids, sans capacité en plus. payments-api tourne en uid 0 sans no_new_privs mais reste isolé. L'isolation est la somme des namespaces, capacités, montages et limites."),
           flag="MOBSEC{metrics-agent}")


def runtime_correlation():
    r = random.Random(1203)
    inv = {"c1a04b22": ("pdf-render", "pdf-render@sha256:5d1e…", "node-a"), "c9f2e1a7": ("pdf-render", "pdf-render@sha256:5d1e…", "node-b"),
           "c33be910": ("recommendations", "recommendations@sha256:91ac…", "node-a"), "c4d07f55": ("ci-runner", "ci-runner@sha256:0b7f…", "node-c"),
           "c5e8a013": ("checkout-api", "checkout-api@sha256:7aa2…", "node-b")}
    base = {"pdf-render": {"processes": ["node", "gs"], "egress": ["storage.internal:443"]},
            "recommendations": {"processes": ["python3"], "egress": ["features.internal:5432"]},
            "ci-runner": {"processes": ["sh", "bash", "git", "make", "node"], "egress": ["git.internal:443", "registry.internal:443"]},
            "checkout-api": {"processes": ["java"], "egress": ["payments.internal:443", "db.internal:5432"]}}
    events, n = [], 0
    def add(ts, cid, typ, **f):
        nonlocal n
        n += 1
        events.append({"id": f"e{n:04d}", "time": soc.hms(soc.DAY + ts), "cid": cid, "type": typ, **f})
    for _ in range(150):
        cid = r.choice(list(inv))
        w = inv[cid][0]
        ts = r.randint(9 * 3600, 17 * 3600)
        if r.random() < 0.6:
            add(ts, cid, "exec", process=r.choice(base[w]["processes"]), parent="containerd-shim" if r.random() < 0.3 else base[w]["processes"][0])
        else:
            add(ts, cid, "connect", process=base[w]["processes"][0], dest=r.choice(base[w]["egress"]))
    # documented change after 14:00: recommendations v2.4 adds a warm-up process and a cache
    for _ in range(6):
        ts = r.randint(14 * 3600 + 60, 17 * 3600)
        add(ts, "c33be910", "exec", process="warmup", parent="python3")
        add(ts + 2, "c33be910", "connect", process="warmup", dest="cache.internal:6379")
    # the incident, on one replica only
    t0 = 15 * 3600 + 12 * 60
    add(t0, "c9f2e1a7", "exec", process="sh", parent="node")
    add(t0 + 4, "c9f2e1a7", "write", process="sh", path="/tmp/.r/kd")
    add(t0 + 9, "c9f2e1a7", "exec", process="/tmp/.r/kd", parent="sh")
    add(t0 + 10, "c9f2e1a7", "connect", process="/tmp/.r/kd", dest="203.0.113.140:8443")
    # decoy: the other replica renders normally around the same time
    add(t0 + 30, "c1a04b22", "exec", process="gs", parent="node")
    events.sort(key=lambda e: (e["time"], e["id"]))
    ev.write("cr-03", "events.jsonl", soc.jl(events))
    ev.write("cr-03", "inventory.json", json.dumps({c: {"workload": w, "image": i, "node": nd} for c, (w, i, nd) in inv.items()}, indent=1, ensure_ascii=False) + "\n")
    ev.write("cr-03", "baseline.json", json.dumps(base, indent=1) + "\n")
    ev.write("cr-03", "changes.txt", "Dec 16 14:00 deploy recommendations v2.4: adds a 'warmup' process at start and a cache at cache.internal:6379 (CHG-2291, approved)\n")
    ev.write("cr-03", "README.txt", "Synthetic runtime events from five running workloads (generated for training), their inventory, their documented\n"
                                    "baselines and the day's changes. One instance behaved in a way nothing explains. Flag: MOBSEC{<instance id>_<remote address>}.\n")
    ev.lab(id="cr-03", title=T("Which instance is not itself?", "Quelle instance n'est plus elle-même ?"), mode="semi-guided", level=6, skills=["containers", "detection", "logs"], tools=["jq"], minutes=20,
           domain="container-runtime", env="synthetic", concepts=["runtime_events", "baseline_deviation", "change_correlation", "instance_attribution"],
           objective=T("Correlate runtime events with inventory, baselines and change records to find the one instance whose behaviour is unexplained.",
                       "Corrèle les événements d'exécution avec l'inventaire, les lignes de base et les changements pour trouver l'instance au comportement inexpliqué."),
           steps=T(["Join events with inventory.json: jq -r '.cid' events.jsonl | sort | uniq -c, then look up each id", "For each event, is the process or destination in the workload's baseline?",
                    "Remove what changes.txt explains", "What is left: which instance, which sequence, which destination?"],
                   ["Relie événements et inventory.json : jq -r '.cid' events.jsonl | sort | uniq -c, puis cherche chaque id", "Pour chaque événement, le processus ou la destination est-il dans la ligne de base ?",
                    "Retire ce que changes.txt explique", "Que reste-t-il : quelle instance, quelle séquence, quelle destination ?"]),
           hints=T(["Two instances run the same image; only one misbehaves.", "A file written and then executed in the same minute is a strong signal.", "The recommendations differences start after the documented change."],
                   ["Deux instances font tourner la même image ; une seule déraille.", "Un fichier écrit puis exécuté dans la même minute est un signal fort.", "Les écarts de recommendations commencent après le changement documenté."]),
           solution=T("Most events match each workload's baseline. recommendations' warmup process and cache connections start after 14:00 and are explained by CHG-2291. ci-runner's shells are its baseline. Left over: instance c9f2e1a7 (pdf-render on node-b) at 15:12: node starts sh, sh writes /tmp/.r/kd, kd runs and connects to 203.0.113.140:8443. The other replica (c1a04b22) only runs gs as usual. The response targets that instance: isolate it, keep its filesystem diff and events, then replace it from the known image.",
                      "La plupart des événements suivent la ligne de base. Le processus warmup et le cache de recommendations commencent après 14:00 et sont expliqués par CHG-2291. Les shells de ci-runner sont normaux. Reste : l'instance c9f2e1a7 (pdf-render sur node-b) à 15:12 : node lance sh, sh écrit /tmp/.r/kd, kd tourne et se connecte à 203.0.113.140:8443. L'autre réplique ne lance que gs."),
           flag="MOBSEC{c9f2e1a7_203.0.113.140}")


def resource_anomaly():
    r = random.Random(1204)
    rows = ["time,workload,cpu_percent_of_limit,nr_throttled"]
    work = ["web", "report-batch", "image-resizer", "thumbnailer"]
    for slot in range(0, 24 * 6):
        h, m = divmod(slot * 10, 60)
        for w in work:
            cpu = r.randint(5, 35)
            if w == "report-batch" and 2 <= h < 3:
                cpu = r.randint(90, 100)
            if w == "web" and h == 10 and m < 30:
                cpu = r.randint(80, 98)
            if w == "image-resizer" and (h, m) >= (4, 10):
                cpu = r.randint(97, 100)
            if w == "thumbnailer" and h == 13 and m in (0, 10):
                cpu = r.randint(85, 95)
            thr = (cpu - 90) * r.randint(20, 40) if cpu > 90 else 0
            rows.append(f"{h:02d}:{m:02d},{w},{cpu},{thr}")
    ev.write("cr-04", "metrics.csv", "\n".join(rows) + "\n")
    ev.write("cr-04", "ps/web.txt", "PID  PPID  ARGS\n1    0     /usr/sbin/nginx -g daemon off;\n7    1     nginx: worker process\n8    1     nginx: worker process\n")
    ev.write("cr-04", "ps/report-batch.txt", "PID  PPID  ARGS\n1    0     python3 /job/report.py --nightly\n")
    ev.write("cr-04", "ps/image-resizer.txt", "PID  PPID  ARGS\n1    0     node /srv/resizer/index.js\n31   1     sh -c cd /tmp && ./kworkerd -o 198.51.100.23:3333 --threads 2\n"
                                              "32   31    ./kworkerd -o 198.51.100.23:3333 --threads 2\n")
    ev.write("cr-04", "ps/thumbnailer.txt", "PID  PPID  ARGS\n1    0     /usr/bin/thumbd --workers 2\n")
    ev.write("cr-04", "flows.csv", "workload,remote,port,first_seen,last_seen,bytes_out\nweb,198.51.100.200,443,00:00,23:59,88123344\n"
                                   "report-batch,10.0.4.12,5432,02:00,02:58,1203344\nimage-resizer,10.0.6.20,443,00:00,23:59,4402211\n"
                                   "image-resizer,198.51.100.23,3333,04:09,23:59,902311\nthumbnailer,10.0.6.20,443,00:00,23:59,1302211\n")
    ev.write("cr-04", "egress_allowlist.txt", "web 198.51.100.200:443 (CDN origin)\nreport-batch 10.0.4.12:5432\nimage-resizer 10.0.6.20:443\nthumbnailer 10.0.6.20:443\n")
    ev.write("cr-04", "tickets.txt", "LT-55  load test of web, 10:00-10:30\nOPS-12 report-batch runs nightly 02:00-03:00\nOPS-19 thumbnailer backlog re-run at 13:00\n")
    ev.write("cr-04", "README.txt", "A day of synthetic resource figures, process listings, network flows and tickets from four services (training data,\n"
                                    "not a capture). Several services were busy. Which one is doing something it should not, and on which remote port?\n"
                                    "Flag: MOBSEC{<service>_<port>}.\n")
    ev.lab(id="cr-04", title=T("Busy day", "Journée chargée"), mode="unguided", level=7, skills=["containers", "detection"], tools=[], minutes=25,
           domain="container-runtime", env="synthetic", concepts=["resource_abuse", "cgroup_throttling", "process_masquerading", "egress_baseline", "ticket_correlation"],
           objective=T("Separate explained from unexplained resource use and confirm an anomaly with process and network evidence.",
                       "Sépare l'usage de ressources expliqué de l'inexpliqué et confirme une anomalie par les processus et le réseau."),
           steps={}, hints=T(["Every busy period but one has a reason written somewhere.", "A name that looks like part of the operating system can still be an ordinary program: look at how it was started.",
                              "Compare each service's connections with what it is allowed to reach."],
                             ["Chaque période chargée sauf une a une raison écrite quelque part.", "Un nom qui ressemble à une partie du système peut être un programme ordinaire : regarde comment il a été lancé.",
                              "Compare les connexions de chaque service à ce qu'il a le droit de joindre."]),
           solution=T("Four services spike. report-batch at 02:00-03:00 (OPS-12), web at 10:00-10:30 (LT-55) and thumbnailer at 13:00 (OPS-19) are explained and return to normal. image-resizer sits at 97-100% of its CPU limit with growing throttling from 04:10 to midnight, with no ticket. Its process list shows sh starting ./kworkerd from /tmp with a remote pool argument: kernel worker threads never run from /tmp with arguments, so the name is a disguise. flows.csv shows a connection to 198.51.100.23:3333 from 04:09, outside its allowlist. Conclusion: unauthorised compute use in image-resizer through port 3333; contain the instance, keep its filesystem and logs, block the destination, and find how it got in (the resizer's upload path).",
                      "Quatre services montent. report-batch (OPS-12), web (LT-55) et thumbnailer (OPS-19) sont expliqués et redescendent. image-resizer reste à 97-100 % de sa limite CPU avec un étranglement croissant de 04:10 à minuit, sans ticket. Sa liste de processus montre sh lançant ./kworkerd depuis /tmp avec un argument de serveur distant : un vrai thread noyau ne tourne pas depuis /tmp avec des arguments. flows.csv montre une connexion vers 198.51.100.23:3333 dès 04:09, hors de sa liste autorisée."),
           flag="MOBSEC{image-resizer_3333}")


POLICY_CHECK = r'''#!/usr/bin/env python3
"""policy_check.py: evaluates policy.txt (an allowlist) on runtime events. Anything not allowed alerts.

    allow <workload> exec <process>
    allow <workload> connect <host:port>
    allow <workload> read <path prefix>

    python3 policy_check.py dev     alerts on dev/events.jsonl scored against dev/labels.txt
    python3 policy_check.py test    held-out test/events.jsonl: prints a completion code; only a policy that
                                    alerts on exactly the malicious events gives the accepted code
"""
import hashlib, json, sys
rules = set()
for n, line in enumerate(open("policy.txt"), 1):
    line = line.split("#")[0].strip()
    if not line:
        continue
    p = line.split()
    if len(p) != 4 or p[0] != "allow" or p[2] not in ("exec", "connect", "read"):
        sys.exit(f"policy.txt line {n}: expected 'allow <workload> exec|connect|read <value>'")
    if p[3] in ("*", "/"):
        sys.exit(f"policy.txt line {n}: wildcards are not allowed")
    rules.add(tuple(p[1:]))
def allowed(e):
    if e["type"] == "read":
        return any(w == e["workload"] and k == "read" and e["value"].startswith(v) for w, k, v in rules)
    return (e["workload"], e["type"], e["value"]) in rules
which = sys.argv[1] if len(sys.argv) > 1 else "dev"
events = [json.loads(l) for l in open(f"{which}/events.jsonl")]
alerts = {e["id"] for e in events if not allowed(e)}
if which == "dev":
    bad = set(open("dev/labels.txt").read().split())
    for e in events:
        if (e["id"] in alerts) != (e["id"] in bad):
            print("false positive" if e["id"] in alerts else "missed        ", e["id"], e["workload"], e["type"], e["value"])
    print(f"alerts {len(alerts)}, malicious {len(bad)}, false positives {len(alerts - bad)}, missed {len(bad - alerts)}")
else:
    print(f"{len(alerts)} alerts on the held-out events")
    print("completion code: MOBSEC{rt_" + hashlib.sha256(",".join(sorted(alerts)).encode()).hexdigest()[:16] + "}")
'''


def runtime_incident():
    base = {"checkout-api": {"exec": ["java"], "connect": ["payments.internal:443", "db.internal:5432"], "read": ["/app/", "/etc/ssl/certs/", "/tmp/render-"]},
            "db-backup": {"exec": ["pg_dump", "gzip"], "connect": ["db.internal:5432", "backup.internal:443"], "read": ["/backup/"]},
            "search": {"exec": ["python3"], "connect": ["index.internal:9200"], "read": ["/srv/search/"]}}
    def events(prefix, seed, attack_seq, extra_benign):
        r = random.Random(seed)
        out, n = [], 0
        def add(w, typ, val, bad):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + r.randint(8 * 3600, 18 * 3600), "workload": w, "type": typ, "value": val, "_bad": bad})
        for _ in range(90):
            w = r.choice(list(base))
            typ = r.choice(["exec", "connect", "read"])
            v = r.choice(base[w][typ])
            add(w, typ, v + ("cache/x509.pem" if typ == "read" and v.endswith("/") else ("42.json" if v.endswith("-") else "")), False)
        for w, typ, v in extra_benign:
            add(w, typ, v, False)
        for w, typ, v in attack_seq:
            add(w, typ, v, True)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    sa = "/var/run/secrets/kubernetes.io/serviceaccount/token"
    dev = events("rt-d", 1301, [("checkout-api", "exec", "sh"), ("checkout-api", "read", sa), ("checkout-api", "exec", "curl"),
                                ("checkout-api", "connect", "10.96.0.1:443"), ("checkout-api", "connect", "203.0.113.66:443")], [])
    # held out: the same intrusion pattern with variations, and documented behaviour that dev did not show
    test = events("rt-t", 1302, [("search", "exec", "sh"), ("search", "exec", "curl"), ("search", "read", sa), ("search", "connect", "203.0.113.67:8443"),
                                 ("checkout-api", "exec", "curl"), ("checkout-api", "connect", "10.96.0.1:443")],
                  [("db-backup", "exec", "gzip"), ("checkout-api", "read", "/etc/ssl/certs/ca-bundle.crt"), ("db-backup", "connect", "backup.internal:443"),
                   ("db-backup", "read", "/backup/2026-12-16.sql")])
    bad_test = {e["id"] for e in test if e["_bad"]}
    ev.write("cr-05", "dev/labels.txt", "\n".join(sorted(e["id"] for e in dev if e["_bad"])) + "\n")
    for name, evs in (("dev", dev), ("test", test)):
        for e in evs:
            e.pop("_bad")
        ev.write("cr-05", f"{name}/events.jsonl", soc.jl(evs))
    doc = ["# Expected behaviour (from the service owners)", ""]
    for w, b in base.items():
        doc += [f"## {w}", f"- runs: {', '.join(b['exec'])}", f"- talks to: {', '.join(b['connect'])}", f"- reads under: {', '.join(b['read'])}", ""]
    doc += ["None of these services uses the cluster's API. db-backup runs nightly and on demand.", ""]
    ev.write("cr-05", "baseline.md", "\n".join(doc))
    ev.write("cr-05", "evidence/access.log", "15:02:11 checkout-api POST /api/render 500 len=18211 src=192.0.2.77\n15:02:13 checkout-api POST /api/render 500 len=18240 src=192.0.2.77\n"
                                             "15:02:20 checkout-api POST /api/render 200 len=18301 src=192.0.2.77\n")
    ev.write("cr-05", "evidence/api_audit.log", "15:03:02 user=system:serviceaccount:shop:checkout verb=list resource=secrets namespace=shop result=allowed\n"
                                                "15:03:04 user=system:serviceaccount:shop:checkout verb=get resource=secrets name=payments-keys namespace=shop result=allowed\n")
    ev.write("cr-05", "evidence/proxy.log", "15:03:09 checkout-api CONNECT 203.0.113.66:443 bytes_out=4211\n")
    ev.write("cr-05", "policy.txt", "# one rule per line: allow <workload> exec|connect|read <value>; see policy_check.py\n")
    ev.write("cr-05", "policy_check.py", POLICY_CHECK)
    ev.write("cr-05", "incident_report.md", template("Incident report", [("Summary", "what happened"), ("Timeline", "times with their source"),
                                                                         ("Impact", "what was reached, what may have left"), ("Containment and recovery", "in order, with what is preserved first"),
                                                                         ("Prevention", "the runtime policy and configuration changes, and how they were tested")]))
    ev.write("cr-05", "form_check.py", FORM_CHECK)
    ev.write("cr-05", "README.txt", "Tuesday 15:20. The shop's services behaved strangely after 15:00. You have the services' expected behaviour, synthetic\n"
                                    "runtime events (dev/ with labels, test/ held out), an access log, an API audit log and a proxy log (training data).\n"
                                    "Deliverables: checkpoints in the app; incident_report.md (python3 form_check.py incident_report.md Summary Timeline Impact\n"
                                    "'Containment and recovery' Prevention); policy.txt, scored by python3 policy_check.py dev, then test.\n"
                                    "Flag: the completion code printed by python3 policy_check.py test.\n")
    flag = "MOBSEC{rt_" + hashlib.sha256(",".join(sorted(bad_test)).encode()).hexdigest()[:16] + "}"
    ev.lab(id="cr-05", title=T("After three o'clock", "Après quinze heures"), mode="unguided", level=7, skills=["containers", "detection", "logs"], tools=["python3"], minutes=50,
           domain="container-runtime", env="synthetic", simulation=True, concepts=["runtime_incident", "allowlist_policy", "held_out_validation", "service_identity", "containment_order"],
           objective=T("Investigate a runtime incident across services, report it, and write a runtime policy that holds on events it has never seen.",
                       "Enquête sur un incident d'exécution entre services, rends compte, et écris une politique qui tient sur des événements jamais vus."),
           steps={}, hints=T(["Read what each service is supposed to do before reading what it did.", "Labels tell you what was bad in dev; the expected-behaviour document tells you what is good everywhere.",
                              "A rule copied from dev's good events can still miss legitimate behaviour that dev never showed."],
                             ["Lis ce que chaque service est censé faire avant de lire ce qu'il a fait.", "Les étiquettes disent ce qui était mauvais en dev ; le document de comportement attendu dit ce qui est bon partout.",
                              "Une règle copiée des bons événements de dev peut manquer un comportement légitime que dev n'a jamais montré."]),
           solution=T("15:02 three oversized POSTs to /api/render from 192.0.2.77, the last one succeeds; checkout-api then runs sh and curl (never part of its baseline), reads its service-account credential at /var/run/secrets/kubernetes.io/serviceaccount/token, calls the cluster API (10.96.0.1:443), where the audit log shows it listing secrets and reading payments-keys, and sends 4 KB to 203.0.113.66:443. Impact: the payments keys must be considered exposed. Order: isolate the instance with a network policy, keep its filesystem diff and events, rotate payments-keys and the service account, remove its secret-read permission and disable credential mounting (no service uses the API), patch the render endpoint, redeploy from the known image. Policy: allow exactly baseline.md (java; payments and db; reads under /app/, /etc/ssl/certs/, /tmp/render- for checkout-api, and the db-backup and search entries). Built only from dev it misses db-backup's gzip and backup reads and checkout's CA bundle in test (false positives), and allowing curl because it looked routine would miss the test intrusion, which moves to search.",
                      "15:02 trois POST surdimensionnés vers /api/render depuis 192.0.2.77, le dernier réussit ; checkout-api lance sh et curl, lit son identifiant de compte de service, appelle l'API du cluster où l'audit montre la liste des secrets et la lecture de payments-keys, et envoie 4 Ko vers 203.0.113.66:443. Les clés de paiement sont à considérer exposées. Ordre : isoler, garder le diff et les événements, renouveler les clés et le compte de service, retirer ses droits, corriger l'endpoint, redéployer. Politique : exactement baseline.md ; construite seulement depuis dev, elle crée des faux positifs en test."),
           flag=flag,
           stages=[mx.stage("entry", "Which service was entered first? (name)", "Quel service a été atteint en premier ? (nom)", ["checkout-api"]),
                   mx.stage("cred", "Which file did the intruder read to obtain more access? (full path)", "Quel fichier l'intrus a-t-il lu pour obtenir plus d'accès ? (chemin complet)", [sa]),
                   mx.stage("what", "Which named item did that access reach? (name)", "Quel élément nommé cet accès a-t-il atteint ? (nom)", ["payments-keys"])])
    return bad_test


# ------------------------------------------------------------------ monitoring and triage ----

def triage_queue():
    r = random.Random(1401)
    assets = {"DB-01": "critical", "SRV-PAY-01": "critical", "FS-02": "high", "WS-40": "low", "WS-12": "low", "WS-19": "low", "APP-03": "high", "SCAN-01": "medium"}
    users = {"farah": ("dba", "on leave until Dec 20"), "ines": ("dba", "on call"), "kofi": ("staff", "-"), "lucas": ("it-admin", "-"), "mei": ("staff", "-"), "svc-backup": ("service", "-")}
    alerts = []
    def a(t, rule, host, user, detail):
        alerts.append({"time": t, "rule": rule, "host": host, "user": user, "detail": detail})
    a("01:12", "Admin login outside hours", "DB-01", "ines", "interactive login at 01:12")
    a("02:40", "Admin login outside hours", "DB-01", "farah", "interactive login at 02:40 from 10.8.0.51")
    a("02:41", "Admin login outside hours", "DB-01", "farah", "interactive login at 02:41 from 10.8.0.51")
    a("03:05", "New service installed", "APP-03", "lucas", "service 'metrics-exporter' installed")
    a("03:20", "New service installed", "FS-02", "lucas", "service 'updsvc' installed")
    a("03:22", "New service installed", "FS-02", "lucas", "service 'updsvc' installed")
    a("04:10", "Connection to listed address", "WS-40", "kofi", "outbound 443 to 203.0.113.99")
    a("05:30", "Connection to listed address", "WS-12", "mei", "outbound 443 to 198.51.100.4")
    a("06:02", "Connection to listed address", "SRV-PAY-01", "svc-backup", "outbound 443 to 203.0.113.99")
    a("06:03", "Connection to listed address", "SRV-PAY-01", "svc-backup", "outbound 443 to 203.0.113.99")
    for _ in range(10):
        a(f"0{r.randint(0, 9)}:{r.randint(10, 59)}", "Port scan", "SCAN-01", "-", "10.0.9.5 probed many ports (scheduled scan)")
    for _ in range(8):
        a(f"0{r.randint(0, 7)}:{r.randint(10, 59)}", "Mass file read", "FS-02", "svc-backup", "backup job read 12,000 files")
    for _ in range(4):
        a(f"0{r.randint(0, 9)}:{r.randint(10, 59)}", "Failed logins", r.choice(["WS-19", "WS-12"]), "mei", "3 failed logins, then success")
    alerts.sort(key=lambda x: (x["time"], x["rule"], x["host"]))
    for i, x in enumerate(alerts, 1):
        x["id"] = f"Q{i:03d}"
    ids = {(x["time"], x["rule"], x["host"], x["user"]): x["id"] for x in alerts}
    esc = sorted([ids[("02:40", "Admin login outside hours", "DB-01", "farah")], ids[("03:20", "New service installed", "FS-02", "lucas")],
                  ids[("06:02", "Connection to listed address", "SRV-PAY-01", "svc-backup")]])
    ev.write("mt-01", "queue.jsonl", soc.jl([{k: x[k] for k in ("id", "time", "rule", "host", "user", "detail")} for x in alerts]))
    ev.write("mt-01", "context/assets.csv", "host,criticality,role\n" + "".join(f"{h},{c},{'vulnerability scanner' if h == 'SCAN-01' else '-'}\n" for h, c in assets.items()))
    ev.write("mt-01", "context/users.csv", "user,role,status\n" + "".join(f"{u},{rl},{st}\n" for u, (rl, st) in users.items()))
    ev.write("mt-01", "context/intel.csv", "indicator,status,note\n203.0.113.99,active,listed 2026-12-10\n198.51.100.4,expired,sinkholed since 2026-10; benign now\n")
    ev.write("mt-01", "context/changes.csv", "id,window,host,description\nCHG-881,03:00-03:15,APP-03,install metrics-exporter (lucas)\nCHG-884,00:00-08:00,FS-02,nightly backup (svc-backup)\n")
    ev.write("mt-01", "README.txt", f"Monday 08:00. {len(alerts)} alerts arrived overnight (synthetic). Triage them with the context files.\n"
                                    "Rules of this SOC: repeated alerts (same rule, host and user within 5 minutes) are one item, named by its first id.\n"
                                    "Close what the context explains. Escalate a remaining item when its host is high or critical, or its user is an\n"
                                    "administrator or a service account. Otherwise handle it at tier 1.\n"
                                    "Flag: MOBSEC{<escalated ids, sorted, joined by ->}.\n")
    ev.lab(id="mt-01", title=T("The overnight queue", "La file de la nuit"), mode="semi-guided", level=4, skills=["soc", "logs"], tools=["jq"], minutes=20,
           domain="soc", env="synthetic", concepts=["enrichment", "deduplication", "prioritisation", "escalation_criteria"],
           objective=T("Enrich, deduplicate and prioritise a queue of alerts with asset, identity, intelligence and change context.",
                       "Enrichis, dédoublonne et priorise une file d'alertes avec le contexte des actifs, des identités, du renseignement et des changements."),
           steps=T(["jq -r '[.rule,.host,.user] | @tsv' queue.jsonl | sort | uniq -c | sort -rn: what is noise, what is rare?", "Merge repeats (same rule, host, user within 5 minutes)",
                    "For each item: does assets, users, intel or changes explain it?", "Apply the escalation rule to what remains"],
                   ["jq -r '[.rule,.host,.user] | @tsv' queue.jsonl | sort | uniq -c | sort -rn : qu'est-ce qui est du bruit, qu'est-ce qui est rare ?", "Fusionne les répétitions (même règle, machine, utilisateur en 5 minutes)",
                    "Pour chaque élément : actifs, utilisateurs, renseignement ou changements l'expliquent-ils ?", "Applique la règle d'escalade à ce qui reste"]),
           hints=T(["Volume is not priority: the loudest rules here are explained.", "An approved change covers the activity it describes, on its host and in its window: nothing else.", "An indicator's status matters as much as its presence."],
                   ["Le volume n'est pas la priorité : les règles les plus bruyantes sont expliquées.", "Un changement approuvé couvre l'activité qu'il décrit, sur sa machine et dans sa fenêtre : rien d'autre.", "Le statut d'un indicateur compte autant que sa présence."]),
           solution=T("Noise first: the port scans come from SCAN-01, the scheduled scanner; the mass file reads are the backup job inside CHG-884; mei's failed-then-successful logins on low workstations are routine. ines is on call, so her 01:12 login is expected. farah is on leave, yet DB-01 (critical) sees her login at 02:40 and again at 02:41: one item, escalate. lucas's metrics-exporter on APP-03 is CHG-881; his 'updsvc' on FS-02 (high) at 03:20 and 03:22 has no change: one item, escalate. 198.51.100.4 is expired and benign. 203.0.113.99 is active: from WS-40 (low, staff) it is a tier-1 ticket; from SRV-PAY-01 (critical, service account) at 06:02 and 06:03: one item, escalate. Three escalations out of the whole night.",
                      "Le bruit d'abord : les scans viennent de SCAN-01, les lectures massives sont la sauvegarde dans CHG-884, les échecs puis succès de mei sont courants. ines est d'astreinte. farah est en congé, pourtant DB-01 (critique) voit sa connexion à 02:40 et 02:41 : un élément, à escalader. Le service 'updsvc' de lucas sur FS-02 (élevé) n'a pas de changement : à escalader. 198.51.100.4 est expiré. 203.0.113.99 est actif : depuis WS-40 (faible) c'est un ticket niveau 1 ; depuis SRV-PAY-01 (critique, compte de service) : à escalader."),
           flag="MOBSEC{" + "-".join(esc) + "}")


# ------------------------------------------------------------------ SIEM operations ----

def siem_shift():
    r = random.Random(1501)
    users = [f"u{i:03d}" for i in range(1, 121)] + ["hamid", "sara", "ivo"]
    scanner, spray = "10.0.9.5", "198.51.100.61"
    # sources: identity provider (UTC, JSON), VPN (UTC, JSON), firewall (local time UTC+1, text), proxy (UTC, JSON, with a gap)
    idp, vpn, fw, proxy = [], [], [], []
    for _ in range(2600):
        t = r.randint(0, 86399)
        u = r.choice(users)
        idp.append({"time": soc.hms(soc.DAY + t) + "Z", "user": u, "src": f"10.0.{r.randint(1, 8)}.{r.randint(2, 250)}", "result": "success" if r.random() < 0.94 else "failure"})
    for i in range(60):
        idp.append({"time": soc.hms(soc.DAY + 3 * 3600 + i * 7) + "Z", "user": r.choice(users), "src": scanner, "result": "failure"})
    t0 = 9 * 3600
    for i, u in enumerate(users[:80]):
        idp.append({"time": soc.hms(soc.DAY + t0 + i * 4) + "Z", "user": u, "src": spray, "result": "failure"})
    idp.append({"time": soc.hms(soc.DAY + t0 + 81 * 4) + "Z", "user": "hamid", "src": spray, "result": "success"})
    idp.sort(key=lambda e: e["time"])
    for _ in range(220):
        t = r.randint(6 * 3600, 20 * 3600)
        vpn.append({"time": soc.hms(soc.DAY + t) + "Z", "user": r.choice(users[:-3]), "assigned": f"10.8.0.{r.randint(10, 250)}", "event": "connect"})
    vpn.append({"time": soc.hms(soc.DAY + t0 + 81 * 4 + 50) + "Z", "user": "hamid", "assigned": "10.8.0.7", "event": "connect"})
    vpn.sort(key=lambda e: e["time"])
    for _ in range(4800):
        t = r.randint(0, 86399)  # fw01 writes local time (UTC+1): a full local day
        fw.append((t, f"10.0.{r.randint(1, 8)}.{r.randint(2, 250)}", f"10.0.{r.randint(10, 30)}.{r.randint(2, 250)}", r.choice([443, 53, 80, 445, 3389]), "allow"))
    th = t0 + 81 * 4 + 50 + 3600
    for k, port in enumerate([445, 445, 3389, 445]):
        fw.append((th + 40 + k * 30, "10.8.0.7", "10.0.20.5", port, "allow"))
    fw.sort()
    fw_txt = "".join(f"Dec 16 {soc.hms(soc.DAY + t)[-8:]} fw01 {act.upper()} src={s} dst={d} dport={p}\n" for t, s, d, p, act in fw if t < 86400)
    for _ in range(3000):
        t = r.randint(0, 86399)
        if 2 * 3600 <= t < 3 * 3600 + 600:
            continue  # the collector was down: no proxy events in this window
        proxy.append({"time": soc.hms(soc.DAY + t) + "Z", "src": f"10.0.{r.randint(1, 8)}.{r.randint(2, 250)}", "host": r.choice(["intranet.example.invalid", "cdn.example.invalid", "mail.example.invalid"]), "bytes": r.randint(200, 90000)})
    proxy.sort(key=lambda e: e["time"])
    ev.write("sl-01", "data/idp.jsonl", soc.jl(idp))
    ev.write("sl-01", "data/vpn.jsonl", soc.jl(vpn))
    ev.write("sl-01", "data/fw01.log", fw_txt)
    ev.write("sl-01", "data/proxy.jsonl", soc.jl(proxy))
    ev.write("sl-01", "data/sources.md", "# Log sources\n\n| source | format | expected volume |\n|---|---|---|\n| idp | JSON lines, time in UTC | ~110 events/hour |\n"
                                         "| vpn | JSON lines, time in UTC | ~15 events/hour in the day |\n| fw01 | text | ~200 lines/hour |\n| proxy | JSON lines, time in UTC | ~125 events/hour |\n\n"
                                         f"Known: {scanner} is the vulnerability scanner (authorised, runs at 03:00).\n")
    # detection: the same behaviour on labelled and held-out sets, scored with mdetect
    def det(prefix, seed, n_spray):
        q = random.Random(seed)
        out, n = [], 0
        def add(ts, user, src, result, bad):
            nonlocal n
            n += 1
            out.append({"id": f"{prefix}{n:04d}", "ts": soc.DAY + ts, "user": user, "src": src, "result": result, "_attack": bad})
        for _ in range(400):
            add(q.randint(0, 86000), q.choice(users), f"10.0.{q.randint(1, 8)}.{q.randint(2, 250)}", "success" if q.random() < 0.9 else "failure", False)
        for i in range(40):
            add(3 * 3600 + i * 6, q.choice(users), scanner, "failure", False)
        for i in range(12):
            add(7 * 3600 + i * 300, "svc-sync", "10.0.3.40", "failure", False)  # a service retrying slowly with an old password
        base = q.randint(8 * 3600, 16 * 3600)
        src = f"198.51.100.{q.randint(100, 200)}"
        for i in range(n_spray):
            add(base + i * 5, users[i], src, "failure", True)
        out.sort(key=lambda e: (e["ts"], e["id"]))
        return out
    flag = soc.detection_sets("sl-01", det("sl1-d", 1502, 25), det("sl1-t", 1503, 30),
                              f"where result == failure\nwhere src != {scanner}\ncount by src >= 10 within 300\n")
    ev.write("sl-01", "rule.txt", "title Many failures from one source\nwhere result == failure\n")
    ev.write("sl-01", "shift_report.md", template("Shift report", [("Data source health", "each source: complete, delayed or missing, with evidence"),
                                                                   ("Normalisation", "time zones and fields you had to align, and how you checked"),
                                                                   ("Detection", "the rule you deployed, its results on labelled data, its known limits"),
                                                                   ("Investigation", "what happened, with times in UTC and their sources"), ("Handover", "open items for the next shift")]))
    ev.write("sl-01", "form_check.py", FORM_CHECK)
    ev.write("sl-01", "README.txt", "Your shift on the log platform (synthetic data for training). The data/ folder holds a day of four sources and their\n"
                                    "description. Deliverables: checkpoints in the app; rule.txt scored by python3 mdetect.py check rule.txt (dev.jsonl is\n"
                                    "labelled, test.jsonl is held out); shift_report.md (python3 form_check.py shift_report.md 'Data source health'\n"
                                    "Normalisation Detection Investigation Handover). Flag: the completion code mdetect prints for the test set.\n")
    ev.lab(id="sl-01", title=T("Night and day on the platform", "Nuit et jour sur la plateforme"), mode="unguided", level=7, skills=["logs", "soc", "detection"], tools=["jq", "python3"], minutes=55,
           domain="logs", env="synthetic", simulation=True, concepts=["source_health", "time_normalisation", "detection_validation", "cross_source_correlation", "shift_reporting"],
           objective=T("Run a shift on a log platform: check source health, normalise time, deploy a rule validated on held-out data, investigate across sources and hand over.",
                       "Tiens un poste sur une plateforme de journaux : santé des sources, normalisation des heures, règle validée sur données réservées, enquête entre sources, passation."),
           steps={}, hints=T(["Before trusting a search, check that every source sent what it should, hour by hour.", "Two sources that record the same moment can be lined up to measure an offset.",
                              "Something loud at 03:00 is documented; something slower may not be."],
                             ["Avant de croire une recherche, vérifie que chaque source a envoyé ce qu'elle devait, heure par heure.", "Deux sources qui notent le même instant permettent de mesurer un décalage.",
                              "Quelque chose de bruyant à 03:00 est documenté ; quelque chose de plus lent peut ne pas l'être."]),
           solution=T("Health: counting events per hour shows proxy empty from 02:00 to 03:10 (collector outage: searches over that window are blind, say so). Normalisation: fw01 has no zone; hamid's VPN session gets 10.8.0.7 at 09:06:14Z and fw01 shows 10.8.0.7 at 10:06:54, so fw01 is UTC+1. Detection: the starting rule fires on the scanner and on svc-sync's slow retries; where result == failure, where src != 10.0.9.5, count by src >= 10 within 300 keeps the bursts only and holds on test. Investigation: at 09:00Z 198.51.100.61 fails against 80 accounts in five minutes, then succeeds as hamid; hamid's VPN session gets 10.8.0.7 and reaches 10.0.20.5 on 445 and 3389 (10:07 local = 09:07Z). Handover: reset hamid, review 10.0.20.5, ask for the proxy gap to be backfilled.",
                      "Santé : le comptage par heure montre proxy vide de 02:00 à 03:10 (panne du collecteur). Normalisation : fw01 n'a pas de fuseau ; la session VPN de hamid reçoit 10.8.0.7 à 09:06:14Z et fw01 voit 10.8.0.7 à 10:06:54 : fw01 est en UTC+1. Détection : exclure le scanner, seuil de 10 en 300 s par source. Enquête : à 09:00Z 198.51.100.61 échoue sur 80 comptes puis réussit en tant que hamid, dont la session VPN atteint 10.0.20.5 en 445 et 3389. Passation : réinitialiser hamid, examiner 10.0.20.5, combler le trou du proxy."),
           flag=flag,
           stages=[mx.stage("gap", "Which source stopped sending data for a while? (source name)", "Quelle source a cessé d'envoyer des données un moment ? (nom de la source)", ["proxy"]),
                   mx.stage("offset", "By how many hours is fw01's clock ahead of UTC? (number)", "De combien d'heures l'horloge de fw01 avance-t-elle sur UTC ? (nombre)", ["1", "+1"]),
                   mx.stage("who", "Which account did the burst of failures finally open? (user name)", "Quel compte la rafale d'échecs a-t-elle fini par ouvrir ? (utilisateur)", ["hamid"])])


if __name__ == "__main__":
    build(IDS, [image_layout, isolation_state, runtime_correlation, resource_anomaly, runtime_incident, triage_queue, siem_shift])
