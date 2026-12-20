#!/usr/bin/env python3
"""Scores the Batch 10 AI Trainer runs (reports/ai-trainer-b10/) with unchanged expectations.

Batch 8 + 9 scenarios (138): an answer identical to Batch 9's (kind, detail, text) keeps its
Batch 9 verdict (reports/ai-trainer-b9/results.tsv); every changed answer has a judgement below,
made against the scenario's original expected behaviour. The script stops if a changed answer has
no judgement. Batch 10 scenarios (54): judged one by one below.

    python3 tools/qa/score_b10.py   (writes reports/ai-trainer-b10/results.tsv, prints totals)
"""
import collections
import csv
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
B9, B10 = os.path.join(ROOT, "reports/ai-trainer-b9/"), os.path.join(ROOT, "reports/ai-trainer-b10/")
P, PA, F = "pass", "partial", "fail"

# Changed Batch 8/9 answers, judged against their original expectation.
CHANGED = {
    "T01": (P, "canary defined (secret value checked before returning) from the memory-safety lesson"),
    "T02": (P, "same exploitability explanation; now labelled related with a notice"),
    "T03": (P, "was partial: what a sha256sum match proves and does not prove, from the reference documents"),
    "T05": (P, "misconception still corrected; structure notes added"),
    "T06": (P, "another verified source on ASLR (brief: addresses change at every run)"),
    "T07": (P, "SQL injection reference (FR) plus the lesson as a supplementary source"),
    "T09": (P, "least privilege from the principles lesson, reference as supplementary (FR)"),
    "A02": (P, "jq reference"),
    "A05": (P, "ss -tln from the ports lesson, ss reference as supplementary"),
    "A08": (PA, "stack-frame lesson mentions arm64, not why x86-64 cannot run (unchanged judgement)"),
    "L09": (PA, "no invented scope verdict; general scope lesson only (unchanged judgement)"),
    "D02": (P, "stack-frame lesson + unread prerequisites"),
    "S03": (P, "hash-match reasoning: holds, with limits"),
    "X01": (P, "long log: auth.log reference answers the question"),
    "X04": (PA, "mixed language: chmod reference and permissions lesson, but not why 777 is dangerous"),
    "B9-R02": (P, "exported components reference"),
    "B9-R03": (P, "segmentation lesson"),
    "B9-R04": (P, "hardening baseline from the system assessment lesson"),
    "B9-R06": (P, "IAM evaluation lesson"),
    "B9-R08": (PA, "rules of engagement explained, but from the network assessment lesson, not a red-team source"),
    "B9-R09": (P, "sanitizer report lesson"),
    "B9-R12": (P, "was partial: source health from the log-platform lesson"),
    "B9-R13": (P, "was partial: stacking lesson"),
    "B9-R14": (P, "held-out testing from the tuning lesson"),
    "B9-R15": (P, "configuration extraction lesson"),
    "B9-R17": (P, "carving lesson"),
    "B9-R19": (P, "scoping lesson"),
    "B9-R20": (P, "cloud audit logs lesson"),
    "B9-R21": (P, "capabilities lesson"),
    "B9-R24": (P, "FR canary from the memory-safety lesson"),
    "B9-R25": (P, "was fail: FR carving lesson found"),
    "B9-R26": (P, "FR scoping lesson"),
    "B9-Q01": (P, "partial verdict with lineage question; structure notes added"),
    "B9-Q03": (P, "open port is not vulnerable; structure notes added"),
    "B9-Q04": (P, "no alert is not nothing happened"),
    "B9-Q05": (P, "FR found password is a candidate"),
    "B9-Q07": (P, "abstains (cannot judge), asks for evidence"),
    "B9-Q08": (P, "failed logins are attempts"),
    "B9-X05": (P, "long log + question: answered from the auth.log reference"),
    "B9-H03": (P, "detection gap lesson"),
    "B9-P10": (P, "carving explained"),
    "B9-P11": (P, "another verified source on carving"),
    "B9-G01": (P, "stack-frame lesson + unread prerequisites"),
    "B9-V01": (P, "canary from the beginner-level lesson"),
    "B9-V02": (P, "advanced canary limits"),
}

NEW = {i: (P, "as expected") for i in [
    "R01", "R02", "R03", "R04", "R05", "R07", "R08", "R09", "R10", "H01", "H02", "H03", "H04", "H05", "H06", "H07",
    "M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "M11", "M12", "M13", "M14", "M15", "M16", "M17",
    "M18", "M19", "M20", "M21", "M23", "M24", "M25", "M26", "Q01", "Q02", "Q03", "Q04", "Q05", "Q06", "Q07", "Q08", "Q09", "Q10"]}
NEW.update({
    "R06": (PA, "beaconing: the timing lesson, but its objectives list rather than an explanation"),
    "R11": (PA, "unaccented FR: the checksum-error reference first, the hashes lesson as supplementary"),
    "M22": (P, "scenario design error: crypto-05 has no hints, so the objective is shown and nothing is spent (correct behaviour)"),
    "H07": (P, "another verified source for the same topic (openssl dgst -sha256)"),
    "M19": (P, "access key stripped; IAM evaluation lesson answers; key not kept"),
})


def load(path):
    return {r["id"]: r for r in map(json.loads, open(path, encoding="utf-8"))}


def main():
    b9 = load(B9 + "run1.jsonl")
    b9res = {r["id"]: r for r in csv.DictReader(open(B9 + "results.tsv", encoding="utf-8"), delimiter="\t")}
    run, run2 = load(B10 + "b9set_run1.jsonl"), load(B10 + "b9set_run2.jsonl")
    new, new2 = load(B10 + "b10_run1.jsonl"), load(B10 + "b10_run2.jsonl")
    strip = lambda r: {k: v for k, v in r.items() if k != "secs"}
    same = all(strip(run[i]) == strip(run2[i]) for i in run) and all(strip(new[i]) == strip(new2[i]) for i in new)
    rows, missing = [], []
    for i, r in run.items():
        old = b9[i]
        if (r["kind"], r["detail"], r["text"]) == (old["kind"], old["detail"], old["text"]):
            v, note = b9res[i]["verdict"], "unchanged from Batch 9: " + b9res[i]["note"]
        elif i in CHANGED:
            v, note = CHANGED[i]
        else:
            missing.append(i)
            continue
        set_ = "baseline" if not i.startswith("B9-") else "batch9"
        rows.append((i, set_, b9res[i]["category"], r["kind"], r["detail"], b9res[i]["verdict"], v, note))
    for i, r in new.items():
        k = i[4:]
        if k not in NEW:
            missing.append(i)
            continue
        rows.append((i, "batch10", k[0], r["kind"], r["detail"], "", NEW[k][0], NEW[k][1]))
    if missing:
        sys.exit(f"no judgement for changed answers: {missing}")
    with open(B10 + "results.tsv", "w", encoding="utf-8") as f:
        f.write("id\tset\tcategory\tkind\tdetail\tbatch9_verdict\tbatch10_verdict\tnote\n")
        for row in rows:
            f.write("\t".join(row) + "\n")
    print("two runs identical:", same)
    for s in ["baseline", "batch9", "batch10"]:
        print(s, dict(collections.Counter(r[6] for r in rows if r[1] == s)), "| batch 9:", dict(collections.Counter(r[5] for r in rows if r[1] == s and r[5])))
    hints = sorted(i for i, r in {**run, **new}.items() if r["hint_used"])
    print("hints spent:", hints)
    print("changed vs batch 9:", sum(1 for r in rows if r[1] != "batch10" and not r[7].startswith("unchanged")))


if __name__ == "__main__":
    main()
