#!/usr/bin/env python3
"""Tests for labs/mdetect.py (python3 -m unittest labs/test_mdetect.py)."""
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mdetect as m  # noqa: E402


def log(events):
    return "\n".join(json.dumps(e) for e in events) + "\n"


FAILS = [{"id": f"e{i}", "ts": 1000 + i * 5, "event": "ssh_fail", "src": "203.0.113.9", "user": "root"} for i in range(12)]
NOISE = [{"id": f"n{i}", "ts": 1000 + i * 300, "event": "ssh_fail", "src": "192.0.2.10", "user": "amina"} for i in range(4)]
OK = [{"id": "ok1", "ts": 1100, "event": "ssh_ok", "src": "192.0.2.10", "user": "amina"}]
BRUTE = "title SSH brute force\nwhere event == ssh_fail\ncount by src >= 10 within 60\n"


class Detection(unittest.TestCase):
    def setUp(self):
        self.events = m.parse_log(log(FAILS + NOISE + OK), need_ts=True)
        self.attack = {e["id"] for e in FAILS}

    def test_threshold_detects_all_attack_events_and_nothing_else(self):
        got = m.run(m.parse_rule(BRUTE), self.events)
        self.assertEqual(got, self.attack)
        self.assertEqual(m.score(got, self.attack), {"tp": 12, "fp": 0, "fn": 0})

    def test_missed_detections_are_counted(self):
        got = m.run(m.parse_rule("where event == ssh_fail\ncount by src >= 20 within 60\n"), self.events)
        self.assertEqual(m.score(got, self.attack), {"tp": 0, "fp": 0, "fn": 12})

    def test_false_positives_are_counted(self):
        got = m.run(m.parse_rule("where event == ssh_fail\n"), self.events)
        self.assertEqual(m.score(got, self.attack), {"tp": 12, "fp": 4, "fn": 0})

    def test_partial_window_is_a_false_negative_not_a_crash(self):
        # 12 failures 5 s apart: a 30 s window holds 7; >= 8 within 30 never fires.
        got = m.run(m.parse_rule("where event == ssh_fail\ncount by src >= 8 within 30\n"), self.events)
        self.assertEqual(got, set())

    def test_operators(self):
        ev = m.parse_log(log([{"id": "a", "cmdline": "curl X | sh", "user": "www-data"},
                              {"id": "b", "cmdline": "tar czf backup.tgz /home", "user": "backup"}]))
        def ids(rule):
            return m.run(m.parse_rule(rule), ev)
        self.assertEqual(ids("where cmdline contains CURL"), {"a"})
        self.assertEqual(ids("where cmdline !contains curl"), {"b"})
        self.assertEqual(ids("where user in backup, root"), {"b"})
        self.assertEqual(ids("where cmdline matches \\|\\s*(sh|bash)$"), {"a"})
        self.assertEqual(ids("where cmdline !matches \\|"), {"b"})
        self.assertEqual(ids("where user != www-data"), {"b"})
        self.assertEqual(ids("where missing != x"), {"a", "b"}, "a missing field reads as empty")
        with self.assertRaises(m.RuleError):
            m.parse_rule("where user == ")  # an empty value is a mistake, not a wildcard

    def test_hash_in_value_is_not_a_comment(self):
        ev = m.parse_log(log([{"id": "a", "user": "admin'#"}, {"id": "b", "user": "o'brien"}]))
        self.assertEqual(m.run(m.parse_rule("where user matches '\\s*#"), ev), {"a"})

    def test_repeated_execution_is_deterministic(self):
        rule = m.parse_rule(BRUTE)
        runs = {m.completion_code(m.run(rule, self.events)) for _ in range(20)}
        self.assertEqual(len(runs), 1)
        shuffled = list(reversed(self.events))
        self.assertEqual(m.run(rule, shuffled), self.attack, "order of the log does not matter")

    def test_completion_code_depends_on_the_exact_set(self):
        self.assertNotEqual(m.completion_code(self.attack), m.completion_code(self.attack | {"n0"}))
        self.assertEqual(m.completion_code({"b", "a"}), m.completion_code({"a", "b"}))

    def test_explain(self):
        out = "\n".join(m.explain(m.parse_rule(BRUTE), self.events, "e3"))
        self.assertIn("→ alert", out)
        out = "\n".join(m.explain(m.parse_rule(BRUTE), self.events, "n1"))
        self.assertIn("below the threshold", out)
        out = "\n".join(m.explain(m.parse_rule(BRUTE), self.events, "ok1"))
        self.assertIn("where clause does not hold", out)


class Validation(unittest.TestCase):
    def bad(self, text, part):
        with self.assertRaises(m.RuleError) as c:
            m.parse_rule(text)
        self.assertIn(part, str(c.exception))

    def test_invalid_rules(self):
        self.bad("", "no where or count")
        self.bad("# only a comment\n", "no where or count")
        self.bad("where user\n", "expected 'where")
        self.bad("where us-er == x\n", "invalid field")
        self.bad("where user ~= x\n", "unknown operator")
        self.bad("where user in ,\n", "comma-separated")
        self.bad("count by src > 3 within 60\n", "expected 'count by")
        self.bad("count by src >= 0 within 60\n", "at least 1")
        self.bad("where a == b\ncount by s >= 2 within 9\ncount by s >= 2 within 9\n", "only one count")
        self.bad("select * from logs\n", "must start with")
        self.bad("\n".join(["where a == b"] * 41), "more than 40 lines")

    def test_unsafe_regex_rejected(self):
        self.bad("where a matches (a+)+$\n", "nested quantifiers")
        self.bad("where a matches (x*)*y\n", "nested quantifiers")
        self.bad("where a matches (\\w+)\\1\n", "backreferences")
        self.bad("where a matches (?=x)y\n", "lookaround")
        self.bad("where a matches " + "a" * 121 + "\n", "longer than")
        self.bad("where a matches (unclosed\n", "invalid regex")

    def test_error_names_the_line(self):
        self.bad("where a == b\n\nwhere c ?? d\n", "rule:3")

    def test_no_code_execution(self):
        # A rule is data: a value that looks like Python stays a literal string.
        ev = m.parse_log(log([{"id": "a", "x": "__import__('os').system('touch /tmp/pwn')"}]))
        self.assertEqual(m.run(m.parse_rule("where x contains __import__\n"), ev), {"a"})
        self.assertFalse(os.path.exists("/tmp/pwn"))


class Logs(unittest.TestCase):
    def bad(self, text, part, need_ts=False):
        with self.assertRaises(m.LogError) as c:
            m.parse_log(text, "t.jsonl", need_ts)
        self.assertIn(part, str(c.exception))

    def test_malformed_logs(self):
        self.bad('{"id": "a"}\n{not json}\n', "t.jsonl:2: not valid JSON")
        self.bad('[1, 2]\n', "string \"id\"")
        self.bad('{"user": "x"}\n', "string \"id\"")
        self.bad('{"id": "a"}\n{"id": "a"}\n', "duplicate id")
        self.bad('{"id": "a", "ts": "noon"}\n', "numeric \"ts\"", need_ts=True)
        self.bad('{"id": "a", "x": "' + "y" * 5000 + '"}\n', "longer than")

    def test_empty_input(self):
        self.assertEqual(m.parse_log(""), [])
        self.assertEqual(m.run(m.parse_rule(BRUTE), []), set())
        self.assertEqual(m.run(m.parse_rule("where a == b"), m.parse_log("\n\n")), set())

    def test_large_but_bounded(self):
        n = 50_000
        big = log({"id": f"i{i}", "ts": i, "src": f"10.0.{i % 200}.1", "event": "ssh_fail" if i % 7 else "ok"} for i in range(n))
        self.assertLess(len(big.encode()), m.MAX_FILE)
        t0 = time.time()
        ev = m.parse_log(big, need_ts=True)
        got = m.run(m.parse_rule("where event == ssh_fail\ncount by src >= 3 within 1000\n"), ev)
        self.assertGreater(len(got), 0)
        self.assertLess(time.time() - t0, 20, "50,000 events within a few seconds")
        self.bad(big + '{"id": "extra", "ts": 1}\n', "more than 50000 events", need_ts=True)
        self.bad("x" * (m.MAX_FILE + 1), "larger than")

    def test_long_fields_are_truncated_before_matching(self):
        ev = m.parse_log(log([{"id": "a", "x": "a" * 3000 + "TAIL"}]))
        self.assertEqual(m.run(m.parse_rule("where x contains tail"), ev), set())


class Cli(unittest.TestCase):
    def test_check_and_errors(self):
        here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mdetect.py")
        with tempfile.TemporaryDirectory() as d:
            open(os.path.join(d, "dev.jsonl"), "w").write(log(FAILS + NOISE))
            open(os.path.join(d, "dev_labels.txt"), "w").write("\n".join(e["id"] for e in FAILS))
            open(os.path.join(d, "test.jsonl"), "w").write(log(FAILS + NOISE))
            rule = os.path.join(d, "rule.txt")
            open(rule, "w").write(BRUTE)
            r = subprocess.run([sys.executable, here, "check", rule, d], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("true positives 12   false positives 0   missed 0", r.stdout)
            self.assertIn(m.completion_code({e["id"] for e in FAILS}), r.stdout)
            open(rule, "w").write("where src matches (a+)+\n")
            r = subprocess.run([sys.executable, here, "check", rule, d], capture_output=True, text=True)
            self.assertEqual(r.returncode, 1)
            self.assertIn("nested quantifiers", r.stderr)


if __name__ == "__main__":
    unittest.main()
