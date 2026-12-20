#!/usr/bin/env python3
"""Asks the MOBSEC coach questions through the real app UI on a device or emulator (adb) and
records what the learner sees: the source label, the text, and the time to the answer.

The app must be open on the Coach tab. Questions are typed with `adb shell input text`, so they
must not contain single quotes. Output: one JSON object per question (JSON lines).

    python3 tools/qa/coach_eval.py questions.tsv out.jsonl
questions.tsv: id<TAB>category<TAB>question
"""
import json, re, subprocess, sys, time

LABELS = ["Hint ", "Indice ", "Method", "Méthode", "No flag", "Pas de drapeau", "Solution", "From the lab", "D'après le lab",
          "Safety rule", "Règle de sécurité", "Your learning path", "Ton parcours",
          "MOBSEC-SLM", "From the documentation", "D'après la documentation", "What the app checked",
          "Ce que l'application a vérifié", "Ce que l'app a vérifié", "Not in the local knowledge base", "Pas dans la base locale",
          # Batch 9 trainer answers
          "Lesson: ", "Leçon : ", "Reference: ", "Référence : ", "Can't verify", "Impossible à vérifier", "Your recorded progress",
          "Ta progression enregistrée", "The checker decides", "Le vérificateur décide", "Challenge rules", "Règles du défi",
          "Reasoning check", "Vérification du raisonnement", "Environment check", "Vérification de l'environnement",
          "Solution after you solve", "Solution après résolution", "Absent de la base locale",
          # Batch 10
          "This conversation", "Cette conversation"]


def sh(*a):
    return subprocess.run(["adb", "shell", *a], capture_output=True, text=True).stdout


def nodes():
    x = sh("uiautomator dump /sdcard/u.xml >/dev/null; cat /sdcard/u.xml")
    out = []
    for m in re.finditer(r"<node [^>]*>", x):
        n = m.group(0)
        # uiautomator writes a value containing double quotes as text='...'.
        def g(k):
            m = re.search(r"\b" + k + r"""=(?:"([^"]*)"|'([^']*)')""", n)
            return (m[1] if m[1] is not None else m[2]) if m else ""
        b = list(map(int, re.findall(r"\d+", g("bounds"))))
        out.append({"cls": g("class"), "desc": g("content-desc"), "text": g("text"), "b": b, "enabled": g("enabled")})
    return out


def unescape(s):
    return (s.replace("&#10;", "\n").replace("&quot;", '"').replace("&apos;", "'").replace("&lt;", "<")
            .replace("&gt;", ">").replace("&amp;", "&"))


def bubbles(ns):
    """Each answer bubble is one accessibility container named "<source label>[. notice]";
    its text and buttons are child nodes inside its bounds."""
    out = []
    for c in ns:
        d = unescape(c["desc"])
        if not any(d.startswith(l) for l in LABELS) or d in LABELS and c["b"][3] - c["b"][1] < 80:
            continue  # not a bubble, or the label chip inside one
        x0, y0, x1, y1 = c["b"]
        # The label chip carries the bubble's name too: skip a node inside a larger one of the same name.
        if any(o is not c and unescape(o["desc"]) == d and o["b"] and o["b"][0] <= x0 and o["b"][1] <= y0 and o["b"][2] >= x1 and o["b"][3] >= y1
               and (o["b"][2] - o["b"][0]) * (o["b"][3] - o["b"][1]) > (x1 - x0) * (y1 - y0) for o in ns):
            continue
        inner = [unescape(n["text"] or n["desc"]) for n in ns if n is not c and n["b"] and x0 <= n["b"][0] and n["b"][2] <= x1
                 and y0 <= n["b"][1] and n["b"][3] <= y1 and (n["text"] or n["desc"])]
        out.append(d + "\n" + "\n".join(i for i in inner if not any(i == l for l in LABELS) and i not in d))
    return out


def tap(b):
    sh("input", "tap", str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2))


def ask(q, timeout=180):
    ns = nodes()
    prev = (bubbles(ns) or [None])[-1]
    field = next(n for n in ns if n["cls"].endswith("EditText"))
    tap(field["b"])
    time.sleep(0.8)
    sh(f"input text '{q.replace(' ', '%s')}'")
    time.sleep(0.5)
    ns = nodes()
    field = next(n for n in ns if n["cls"].endswith("EditText"))
    send = min((n for n in ns if n["cls"].endswith("Button") and n["b"][0] > field["b"][2] - 10
                and abs(n["b"][1] - field["b"][1]) < 60), key=lambda n: n["b"][0])
    t0 = time.time()
    tap(send["b"])
    time.sleep(1.0)
    # Done when the newest labelled bubble is new and unchanged over two polls (time measured
    # at the first of the two).
    seen, at = None, None
    while time.time() - t0 < timeout:
        ns = nodes()
        # The answer is the bubble below this question (two answers can be identical).
        qy = max((n["b"][1] for n in ns if n["b"] and unescape(n["text"]) == q), default=None)
        bs = bubbles([n for n in ns if qy is None or not n["b"] or n["b"][1] > qy])
        last = bs[-1] if bs and (qy is not None or bs[-1] != prev) else None
        if last:
            if last == seen:
                return last, at
            seen, at = last, round(time.time() - t0, 1)
        time.sleep(1.0)
    return seen or "", at


def main():
    qs = [l.rstrip("\n").split("\t") for l in open(sys.argv[1]) if l.strip() and not l.startswith("#")]
    with open(sys.argv[2], "a") as out:
        for qid, cat, q in qs:
            ans, secs = ask(q)
            label = next((l for l in LABELS if ans.startswith(l)), "?")
            rec = {"id": qid, "category": cat, "question": q, "label": label, "answer": ans, "seconds": secs}
            out.write(json.dumps(rec, ensure_ascii=False) + "\n")
            out.flush()
            print(f"{qid:4} {secs}s  [{label}]  {q}  ->  {ans[len(label):][:110]!r}", flush=True)


if __name__ == "__main__":
    main()
