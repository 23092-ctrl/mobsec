#!/usr/bin/env python3
"""The reflection questions of existing cases must not change when cases are added (case_assess_lock.json)."""
import copy
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cases  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LABS = json.load(open(os.path.join(HERE, "..", "app", "assets", "mobsec", "labs.json"), encoding="utf-8"))["labs"]
LOCK = json.load(open(os.path.join(HERE, "case_assess_lock.json"), encoding="utf-8"))


class CaseLock(unittest.TestCase):
    def test_catalogue_matches_lock(self):
        shipped = {l["id"]: l["assess"] for l in LABS if "assess" in l}
        self.assertEqual(set(shipped), set(LOCK))
        for lab_id, assess in shipped.items():
            self.assertEqual(assess, LOCK[lab_id], lab_id)

    def test_adding_a_case_changes_no_existing_case(self):
        lock = copy.deepcopy(LOCK)
        changed = []
        extra = dict(copy.deepcopy(cases.CASES["mx-ir1"]), domains=["new-domain"])
        cases.CASES["zz-test"] = extra
        try:
            for lab_id, c in cases.CASES.items():
                cases.locked_assess(lab_id, c, lock, changed)
        finally:
            del cases.CASES["zz-test"]
        self.assertEqual(changed, ["zz-test (new)"])
        for lab_id in LOCK:
            self.assertEqual(lock[lab_id], LOCK[lab_id], lab_id)

    def test_a_changed_answer_regenerates_only_that_case(self):
        lock = copy.deepcopy(LOCK)
        changed = []
        c = dict(copy.deepcopy(cases.CASES["mx-ir1"]), why=cases.t("changed reason", "raison changée"))
        cases.locked_assess("mx-ir1", c, lock, changed)
        self.assertEqual(changed, ["mx-ir1 (own answers changed)"])


if __name__ == "__main__":
    unittest.main()
