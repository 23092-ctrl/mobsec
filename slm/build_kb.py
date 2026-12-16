#!/usr/bin/env python3
"""Builds slm/kb/kb.json: every document the coach can retrieve, in English and French.

Tool availability, package versions and installed sizes come from Alpine's official package
index for v3.24 aarch64 (slm/kb/raw/APKINDEX-*.txt, downloaded from dl-cdn.alpinelinux.org).

    python3 build_kb.py
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "kb"))
from commands import COMMANDS  # noqa: E402
from concepts import CONCEPTS  # noqa: E402
from errors import ERRORS  # noqa: E402
from features import FEATURES  # noqa: E402
from tools import LAB_ONLY, TOOLS  # noqa: E402

ALPINE = "3.24"
ARCH = "aarch64"


def apk_index():
    """package name → {version, size (bytes installed), repo, description}"""
    out = {}
    for repo in ("main", "community"):
        path = os.path.join(HERE, "kb", "raw", f"APKINDEX-{repo}.txt")
        rec = {}
        for line in list(open(path, encoding="utf-8")) + [""]:
            line = line.rstrip("\n")
            if not line:
                if "P" in rec:
                    out.setdefault(rec["P"], {"version": rec.get("V"), "size": int(rec.get("I", 0)), "repo": repo,
                                              "description": rec.get("T", "")})
                rec = {}
                continue
            if len(line) > 2 and line[1] == ":":
                rec[line[0]] = line[2:]
    return out


def mb(n):
    return f"{n / 1e6:.1f}"


def tool_doc(t, p):
    """A toolbox document. `p` is the package index record, or None when unavailable."""
    avail = p is not None
    meta = {"tool": t["id"], "pkg": t["pkg"], "available": avail, "category": t["cat"],
            "offensive": t["offensive"], "example": t["example"]}
    if avail:
        meta.update(version=p["version"], size_mb=mb(p["size"]), repo=p["repo"])
    texts = {}
    for lang in ("en", "fr"):
        what = f"{t['id']} {t[lang]}."
        ex = f" Example: {t['example']} ({t['ex_' + lang]})." if lang == "en" else f" Exemple : {t['example']} ({t['ex_' + lang]})."
        if avail:
            pk = (f" Package {t['pkg']} {p['version']}, {mb(p['size'])} MB installed, Alpine {ALPINE} {ARCH}."
                  if lang == "en" else
                  f" Paquet {t['pkg']} {p['version']}, {mb(p['size'])} Mo installé, Alpine {ALPINE} {ARCH}.")
        else:
            alt = t.get("alt_" + lang, "")
            pk = (f" Not available: {alt}." if lang == "en" else f" Non disponible : {alt}.")
        safe = (" " + LAB_ONLY[lang]) if t["offensive"] else ""
        texts[lang] = what + ex + pk + safe
    return {"id": f"tool:{t['id']}", "kind": "tool", "title": t["id"], "text": texts, "meta": meta}


def command_doc(c):
    cid, en, fr, ex, ex_en, ex_fr = c
    return {"id": f"cmd:{cid}", "kind": "command", "title": cid,
            "text": {"en": f"{cid} {en}. Example: {ex} {ex_en}.", "fr": f"{cid} {fr}. Exemple : {ex} {ex_fr}."},
            "meta": {"command": cid, "example": ex}}


def error_doc(e):
    fr = e["fr"][0].lower() + e["fr"][1:]
    return {"id": f"err:{e['id']}", "kind": "error", "title": e["msg"].split("\n")[0],
            "text": {"en": f"Error \"{e['msg']}\": {e['en']} Fix: {e['fix_en']}",
                     "fr": f"Erreur « {e['msg']} » : {fr} Solution : {e['fix_fr']}"},
            "meta": {"error": e["id"], "msg": e["msg"], "action": e["action"]}}


def concept_doc(c, kind="concept"):
    """Concepts and features: the document starts with its topic, so retrieval and the model can
    tell which document answers the question; the answer itself is kept in meta."""
    cid, ten, tfr, aen, afr = c
    prefix = "concept" if kind == "concept" else "feature"
    return {"id": f"{prefix}:{cid}", "kind": kind, "title": ten,
            "text": {"en": f"{ten[0].upper() + ten[1:]}: {aen}", "fr": f"{tfr[0].upper() + tfr[1:]} : {afr}"},
            "meta": {"topic_en": ten, "topic_fr": tfr, "answer_en": aen, "answer_fr": afr,
                     **({"name_en": ten, "name_fr": tfr} if kind == "feature" else {})}}


def main():
    idx = apk_index()
    docs = [tool_doc(t, idx.get(t["pkg"])) for t in TOOLS]
    docs += [command_doc(c) for c in COMMANDS]
    docs += [error_doc(e) for e in ERRORS]
    docs += [concept_doc(c) for c in CONCEPTS]
    docs += [concept_doc(f, "feature") for f in FEATURES]
    # Flat files for the app (Rust reads them without a JSON parser): one document per line.
    for lang in ("en", "fr"):
        with open(os.path.join(HERE, "kb", f"kb_{lang}.tsv"), "w", encoding="utf-8") as f:
            for d in docs:
                tmpl = d["meta"].get("msg", "") if d["kind"] == "error" else ""
                cells = [d["id"], d["title"], d["text"][lang], tmpl]
                f.write("\t".join(c.replace("\t", " ").replace("\n", "\\n") for c in cells) + "\n")
    # The toolbox catalogue the app uses to answer check_tool_compatibility (one tool per line).
    with open(os.path.join(HERE, "kb", "tools.tsv"), "w", encoding="utf-8") as f:
        f.write("tool\tpackage\tavailable\tversion\tsize_mb\tcategory\toffensive\texample\n")
        for d in docs:
            if d["kind"] != "tool":
                continue
            m = d["meta"]
            f.write("\t".join([m["tool"], m["pkg"], "yes" if m["available"] else "no", m.get("version", ""),
                               m.get("size_mb", ""), m["category"], "yes" if m["offensive"] else "no", m["example"]]) + "\n")
    out = os.path.join(HERE, "kb", "kb.json")
    json.dump({"alpine": ALPINE, "arch": ARCH, "docs": docs}, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    kinds = {}
    for d in docs:
        kinds[d["kind"]] = kinds.get(d["kind"], 0) + 1
    missing = [d["title"] for d in docs if d["kind"] == "tool" and not d["meta"]["available"]]
    print(f"{len(docs)} documents {kinds} → {out}")
    print("tools not in Alpine", ALPINE, ARCH + ":", ", ".join(missing))


if __name__ == "__main__":
    main()
