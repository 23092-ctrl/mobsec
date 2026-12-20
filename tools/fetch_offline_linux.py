#!/usr/bin/env python3
"""Builds MOBSEC's offline Linux bundle: Alpine's minirootfs and the signed .apk packages the labs
need (with every dependency the base system lacks), so Linux and the labs install in airplane mode.

    python3 tools/fetch_offline_linux.py --sizes            # only print what it would ship
    python3 tools/fetch_offline_linux.py ARCH [ARCH...]     # write app/assets/linux/<arch>/

Arch: aarch64 (phones) or x86_64 (emulator). Packages are Alpine's own signed files: `apk add`
verifies them with the keys already in the rootfs, offline. The minirootfs is checked against
the SHA-256 pinned in app/lib/linuxenv/linux_env.dart. Output per arch: rootfs.tar.gz,
packages/*.apk and manifest.json (package list, sizes, SHA-256).
"""
import hashlib
import io
import json
import os
import re
import sys
import subprocess
import tarfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ALPINE = "3.24.2"
BRANCH = "v3.24"
# Any official Alpine mirror works: the rootfs SHA-256 is pinned and apk verifies package signatures.
MIRROR = os.environ.get("ALPINE_MIRROR", "https://dl-cdn.alpinelinux.org/alpine")
# The packages the labs' tools come from (labs.json "tools" mapped through tools.tsv).
# Tools used by few labs and heavy (john 33 MB, exiftool + perl 16 MB, hydra's libraries 11 MB,
# nmap, ffuf) stay toolbox downloads; the core set covers the other labs offline.
LAB_PACKAGES = ["python3", "jq", "curl", "binutils", "unzip", "file", "xxd", "netcat-openbsd", "tcpdump"]


CACHE = os.environ.get("ALPINE_CACHE", os.path.join(ROOT, "build", "alpine-cache"))


def fetch(url):
    """Downloads once into a cache outside the app (build/ is not committed)."""
    path = os.path.join(CACHE, url.split("/alpine/", 1)[1])
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        # curl resumes and retries: the CDN connection drops on slow links.
        subprocess.run(["curl", "-fsSL", "--retry", "8", "--retry-all-errors", "--retry-delay", "3", "-C", "-", "-o", path + ".part", url], check=True)
        os.replace(path + ".part", path)
    return open(path, "rb").read()


def rootfs_sha(arch):
    src = open(os.path.join(ROOT, "app/lib/linuxenv/linux_env.dart"), encoding="utf-8").read()
    abi = {"aarch64": "arm64-v8a", "x86_64": "x86_64"}[arch]
    return re.search(r"'" + abi + r"': \('" + arch + r"', '([0-9a-f]{64})'\)", src).group(1)


def index(arch):
    """name -> fields, plus provides -> name, for main and community."""
    pkgs, provides = {}, {}
    for repo in ["main", "community"]:
        data = fetch(f"{MIRROR}/{BRANCH}/{repo}/{arch}/APKINDEX.tar.gz")
        with tarfile.open(fileobj=io.BytesIO(data)) as t:
            text = t.extractfile("APKINDEX").read().decode()
        for block in text.strip().split("\n\n"):
            f = {}
            for line in block.splitlines():
                k, _, v = line.partition(":")
                f[k] = v
            f["repo"] = repo
            name = f["P"]
            pkgs.setdefault(name, f)
            for p in f.get("p", "").split():
                provides.setdefault(re.split(r"[=<>~]", p)[0], name)
    return pkgs, provides


def base_installed(rootfs):
    with tarfile.open(fileobj=io.BytesIO(rootfs)) as t:
        name = next(n for n in t.getnames() if n.lstrip("./") == "lib/apk/db/installed")
        db = t.extractfile(name).read().decode()
    names, prov = set(), set()
    for block in db.strip().split("\n\n"):
        for line in block.splitlines():
            if line.startswith("P:"):
                names.add(line[2:])
            if line.startswith("p:"):
                prov.update(re.split(r"[=<>~]", p)[0] for p in line[2:].split())
    return names, prov


def closure(pkgs, provides, wanted, have, have_prov):
    out, todo = [], list(wanted)
    while todo:
        n = todo.pop()
        name = n if n in pkgs else provides.get(n)
        if name is None:
            raise SystemExit(f"cannot resolve {n}")
        if name in have or n in have_prov or name in out:
            continue
        out.append(name)
        for d in pkgs[name].get("D", "").split():
            if d.startswith("!"):
                continue
            todo.append(re.split(r"[=<>~]", d)[0])
    return sorted(out)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    sizes_only = "--sizes" in sys.argv
    for arch in args or ["aarch64", "x86_64"]:
        rootfs = fetch(f"{MIRROR}/{BRANCH}/releases/{arch}/alpine-minirootfs-{ALPINE}-{arch}.tar.gz")
        sha = hashlib.sha256(rootfs).hexdigest()
        if sha != rootfs_sha(arch):
            raise SystemExit(f"{arch}: minirootfs SHA-256 {sha} differs from the pinned value")
        have, have_prov = base_installed(rootfs)
        pkgs, provides = index(arch)
        need = closure(pkgs, provides, LAB_PACKAGES, have, have_prov)
        total = sum(int(pkgs[n]["S"]) for n in need)
        print(f"{arch}: rootfs {len(rootfs) / 1e6:.1f} MB, {len(need)} packages {total / 1e6:.1f} MB")
        for n in sorted(need, key=lambda n: -int(pkgs[n]["S"]))[:12]:
            print(f"   {n:28} {int(pkgs[n]['S']) / 1e6:6.2f} MB")
        if sizes_only:
            continue
        out = os.path.join(ROOT, "app/assets/linux", arch)
        os.makedirs(os.path.join(out, "packages"), exist_ok=True)
        open(os.path.join(out, "rootfs.tar.gz"), "wb").write(rootfs)
        manifest = {"alpine": ALPINE, "arch": arch, "rootfs_sha256": sha, "requested": LAB_PACKAGES, "packages": []}
        for n in need:
            f = pkgs[n]
            fname = f"{n}-{f['V']}.apk"
            data = fetch(f"{MIRROR}/{BRANCH}/{f['repo']}/{arch}/{fname}")
            open(os.path.join(out, "packages", fname), "wb").write(data)
            manifest["packages"].append({"name": n, "version": f["V"], "file": fname, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
