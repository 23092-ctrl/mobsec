#!/usr/bin/env python3
"""Solves every lab inside the MOBSEC app's own Linux on an Android emulator or rooted device.

Unlike labs/verify_labs.py (which runs on the development machine), every command here runs on
the device, inside the app's Alpine rootfs, through the app's own proot binary, as the app's
Linux user: the environment a learner gets. Services are started the way the app starts them
(LinuxEnv.spawn: proot without --kill-on-exit); each lab is first reinstalled from the copy the
app installed, so solving one lab does not affect another.

Needs: adb with root (`adb root`, emulator images allow it), the app installed with Linux, all
labs and the toolbox starter kit installed from the app's UI.

    python3 tools/qa/inapp_labs.py [--csv out.csv] [lab-id ...]
"""
import csv, hashlib, json, os, re, shlex, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "labs"))
CAT = json.load(open(os.path.join(ROOT, "app", "assets", "mobsec", "labs.json")))["labs"]
PKG = "dev.mobsec.app"
BASE = f"/data/data/{PKG}/files/linux"  # the app's spelling: proot's link2symlink links use it
RFS = f"{BASE}/alpine"


def solvers():
    """The SOLVE table from labs/verify_labs.py, without running that script."""
    src = open(os.path.join(ROOT, "labs", "verify_labs.py")).read()
    start = src.index("SOLVE = {")
    end = src.index("\n}\n", start) + 2
    ns = {}
    exec(src[start:end], ns)
    return ns["SOLVE"]


def adb(*a, timeout=180):
    return subprocess.run(["adb", "shell", *a], capture_output=True, text=True, timeout=timeout)


def main():
    args = sys.argv[1:]
    out_csv = None
    if args[:1] == ["--csv"]:
        out_csv, args = args[1], args[2:]
    SOLVE = solvers()
    uid = adb("stat", "-c", "%u", f"/data/user/0/{PKG}").stdout.strip()
    lib = re.search(r"legacyNativeLibraryDir=(\S+)", adb("pm", "dump", PKG).stdout)[1]
    abi = "x86_64" if adb("ls", f"{lib}/x86_64/libproot.so").returncode == 0 else "arm64"
    lib = f"{lib}/{abi}"
    env = (f"LD_LIBRARY_PATH={lib} PROOT_LOADER={lib}/libproot-loader.so PROOT_TMP_DIR={BASE}/tmp HOME=/root USER=root "
           "TERM=xterm-256color LANG=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TMPDIR=/tmp")

    def proot(cmd, cwd="/root", kill=True, background=False, timeout=180):
        inner = (f"{env} {lib}/libproot.so {'--kill-on-exit ' if kill else ''}--link2symlink -0 -r {RFS} "
                 f"-b /dev -b /proc -b /sys -b /dev/urandom:/dev/random -w {shlex.quote(cwd)} /bin/sh -lc {shlex.quote(cmd)}")
        if background:
            inner = f"({inner}) </dev/null >/dev/null 2>&1 &"
        return adb(f"su {uid} sh -c {shlex.quote(inner)}", timeout=timeout)

    # Files written through adb (even as the app's UID) get no SELinux categories, and the app
    # may then be denied them: relabel the app's Linux tree with the app's own label afterwards.
    ctx = adb("ls", "-Zd", f"/data/data/{PKG}/files").stdout.split()[0]

    def relabel():
        adb(f"chcon -hR {ctx} {BASE}")

    # A pristine copy of every lab, taken from what the app installed (reset between labs).
    # Per lab: a lab installed after the first run (new catalogue entries) gets its copy too.
    # Unguided cases live in /root/cases/<code> (labs/cases.py); their copy is keyed by that code.
    # A copy is refreshed when its archive marker differs from the installed one (archive changed).
    proot("mkdir -p /root/.labs-pristine && for d in /root/labs/*/ /root/cases/*/; do [ -d $d ] || continue; n=$(basename $d); "
          "cmp -s $d/.archive_sha256 /root/.labs-pristine/$n/.archive_sha256 || { rm -rf /root/.labs-pristine/$n; cp -a $d /root/.labs-pristine/$n; }; done")
    rows, ok = [], 0
    for lab in CAT:
        i = lab["id"]
        if args and i not in args:
            continue
        t0 = time.time()
        name = lab["case"]["code"] if "case" in lab else i
        home = f"/root/cases/{name}" if "case" in lab else f"/root/labs/{i}"
        proot(f"rm -rf {home} && cp -a /root/.labs-pristine/{name} {home}")
        service = adb("ls", f"{RFS}{home}/start.sh").returncode == 0
        if service:
            proot(f"sh {home}/start.sh", kill=False, background=True)
            time.sleep(2.5)
        try:
            r = proot(SOLVE[i], cwd=f"{home}/files", timeout=150)
            out, err = r.stdout, r.stderr
        except subprocess.TimeoutExpired:
            out, err = "", "timeout"
        if service:
            proot(f"[ -f {home}/server.pid ] && kill $(cat {home}/server.pid) 2>/dev/null; true")
        flags = re.findall(r"MOBSEC\{[^}]*\}", out)
        good = any(hashlib.sha256(f.encode()).hexdigest() == lab["flag_sha256"] for f in flags)
        ok += good
        secs = round(time.time() - t0, 1)
        print(f"{'PASS' if good else 'FAIL'}  {i:13} {secs:5}s  {'' if good else (err.strip()[-160:] or out.strip()[-160:])}", flush=True)
        rows.append({"id": i, "dir": home, "title": lab["title"]["en"], "level": lab["level"], "mode": lab["mode"],
                     "skills": " ".join(lab["skills"]), "tools": " ".join(lab.get("tools", [])),
                     "service": "yes" if service else "no", "objective": lab["objective"]["en"],
                     "solution": SOLVE[i], "flag_matches_hash": "yes" if good else "no",
                     "result": "PASS" if good else "FAIL", "seconds": secs,
                     "stderr_tail": "" if good else err.strip()[-300:]})
    relabel()
    print(f"{ok}/{len(rows)} labs solved inside the app's Linux")
    if out_csv:
        with open(out_csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)
    return 0 if ok == len(rows) else 1


if __name__ == "__main__":
    sys.exit(main())
