#!/usr/bin/env python3
"""mdetect: a small, bounded detection-rule engine for MOBSEC's detection-engineering labs.

Rules are data, never code: nothing is evaluated or imported from a rule or a log.

Rule syntax (one clause per line; a line starting with # is a comment; blank lines ignored):

    title <free text>                       optional, shown in explanations
    where <field> <op> <value>              all where clauses must hold (AND)
    count by <field> >= <N> within <S>      optional threshold: alert on every matching event of a
                                            group (same <field> value) that lies in a window of
                                            <S> seconds containing at least <N> matching events

    <field>  letters, digits, _ and . (for example src, user, cmdline)
    <op>     ==  !=  contains  !contains  in  matches  !matches
    <value>  the rest of the line, trimmed (no quoting). `in` takes a comma-separated list.
             contains/matches are case-insensitive; == and != are exact.

Regular expressions (matches, !matches) are restricted so that matching stays fast: at most 120
characters, no backreferences, no lookaround, no nested quantifiers such as (a+)+, and fields
are truncated to 2,000 characters before matching.

Logs are JSON lines: one object per line with a unique string "id" and, for threshold rules, a
numeric "ts" (seconds). Limits: 5 MB per file, 50,000 events, 4,096 characters per line. A
malformed line is an error that names the line; nothing is skipped silently.

Commands
    python3 mdetect.py run     RULE LOG           ids the rule alerts on, sorted
    python3 mdetect.py explain RULE LOG ID        why that event did or did not alert
    python3 mdetect.py live    RULE LOG           does the rule fire on this (live) log?
    python3 mdetect.py check   RULE [DIR]         DIR/dev.jsonl scored against DIR/dev_labels.txt
                                                  (true/false positives, misses); DIR/test.jsonl,
                                                  unlabelled, gives a completion code

The completion code is a hash of the exact set of test events the rule alerts on. It is accepted
only if that set is exactly the attack events: the answer is not stored in this lab. Tune your
rule on the dev set; the test set is held out. Like any offline checker this can be fooled by
editing it, which only fools yourself.
"""
import hashlib
import json
import os
import re
import sys

MAX_FILE = 5 * 1024 * 1024
MAX_EVENTS = 50_000
MAX_LINE = 4096
MAX_RULE_LINES = 40
MAX_REGEX = 120
MAX_FIELD = 2000
OPS = ("==", "!=", "contains", "!contains", "in", "matches", "!matches")
FIELD_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_.]{0,63}")


class RuleError(ValueError):
    pass


class LogError(ValueError):
    pass


def check_regex(pattern, where):
    if len(pattern) > MAX_REGEX:
        raise RuleError(f"{where}: regex longer than {MAX_REGEX} characters")
    if re.search(r"\\[1-9]|\(\?[=!<]|\(\?P=", pattern):
        raise RuleError(f"{where}: backreferences and lookaround are not allowed")
    # A quantified group that itself contains a quantifier: (a+)+, (a*)*, (a|b+){2,}
    if re.search(r"\([^()]*[+*}][^()]*\)\s*[+*{]", pattern):
        raise RuleError(f"{where}: nested quantifiers such as (a+)+ are not allowed")
    try:
        return re.compile(pattern, re.I)
    except re.error as e:
        raise RuleError(f"{where}: invalid regex: {e}") from None


class Rule:
    def __init__(self, title, wheres, count):
        self.title, self.wheres, self.count = title, wheres, count


def parse_rule(text, name="rule"):
    """Validates and parses a rule; raises RuleError with the line number on any problem."""
    lines = text.splitlines()
    if len(lines) > MAX_RULE_LINES:
        raise RuleError(f"{name}: more than {MAX_RULE_LINES} lines")
    title, wheres, count = "", [], None
    for n, raw in enumerate(lines, 1):
        line = raw.strip()
        at = f"{name}:{n}"
        if not line or line.startswith("#"):
            continue
        word = line.split(None, 1)[0]
        if word == "title":
            title = line[5:].strip()
        elif word == "where":
            p = line.split(None, 3)
            if len(p) < 4:
                raise RuleError(f"{at}: expected 'where <field> <op> <value>'")
            _, field, op, value = p
            if not FIELD_RE.fullmatch(field):
                raise RuleError(f"{at}: invalid field name '{field}'")
            if op not in OPS:
                raise RuleError(f"{at}: unknown operator '{op}' (use one of {', '.join(OPS)})")
            value = value.strip()
            compiled = check_regex(value, at) if op in ("matches", "!matches") else None
            if op == "in":
                value = [v.strip() for v in value.split(",") if v.strip()]
                if not value:
                    raise RuleError(f"{at}: 'in' needs a comma-separated list")
            wheres.append((field, op, value, compiled, n))
        elif word == "count":
            m = re.fullmatch(r"count by ([A-Za-z_][A-Za-z0-9_.]{0,63}) >= (\d{1,6}) within (\d{1,7})", line)
            if not m:
                raise RuleError(f"{at}: expected 'count by <field> >= <N> within <seconds>'")
            if count:
                raise RuleError(f"{at}: only one count clause is allowed")
            if int(m[2]) < 1 or int(m[3]) < 1:
                raise RuleError(f"{at}: N and seconds must be at least 1")
            count = (m[1], int(m[2]), int(m[3]))
        else:
            raise RuleError(f"{at}: a line must start with title, where or count, not '{word}'")
    if not wheres and not count:
        raise RuleError(f"{name}: the rule has no where or count clause")
    return Rule(title, wheres, count)


def load_rule(path):
    if os.path.getsize(path) > 64 * 1024:
        raise RuleError(f"{path}: rule file too large")
    with open(path, encoding="utf-8") as f:
        return parse_rule(f.read(), os.path.basename(path))


def parse_log(text, name="log", need_ts=False):
    """Parses JSON-lines events; raises LogError naming the line on any problem."""
    if len(text.encode("utf-8")) > MAX_FILE:
        raise LogError(f"{name}: larger than {MAX_FILE // (1024 * 1024)} MB")
    events, seen = [], set()
    for n, line in enumerate(text.splitlines(), 1):
        if not line.strip():
            continue
        if len(line) > MAX_LINE:
            raise LogError(f"{name}:{n}: line longer than {MAX_LINE} characters")
        try:
            e = json.loads(line)
        except json.JSONDecodeError as err:
            raise LogError(f"{name}:{n}: not valid JSON ({err.msg})") from None
        if not isinstance(e, dict) or not isinstance(e.get("id"), str) or not e["id"]:
            raise LogError(f"{name}:{n}: each event must be an object with a string \"id\"")
        if e["id"] in seen:
            raise LogError(f"{name}:{n}: duplicate id {e['id']}")
        if need_ts and not isinstance(e.get("ts"), (int, float)):
            raise LogError(f"{name}:{n}: threshold rules need a numeric \"ts\"")
        seen.add(e["id"])
        events.append(e)
        if len(events) > MAX_EVENTS:
            raise LogError(f"{name}: more than {MAX_EVENTS} events")
    return events


def load_log(path, need_ts=False):
    if os.path.getsize(path) > MAX_FILE:
        raise LogError(f"{path}: larger than {MAX_FILE // (1024 * 1024)} MB")
    with open(path, encoding="utf-8") as f:
        return parse_log(f.read(), os.path.basename(path), need_ts)


def _value(e, field):
    v = e.get(field, "")
    return ("" if v is None else str(v))[:MAX_FIELD]


def clause_holds(e, clause):
    field, op, value, compiled, _ = clause
    v = _value(e, field)
    if op == "==":
        return v == value
    if op == "!=":
        return v != value
    if op == "contains":
        return value.lower() in v.lower()
    if op == "!contains":
        return value.lower() not in v.lower()
    if op == "in":
        return v in value
    if op == "matches":
        return compiled.search(v) is not None
    return compiled.search(v) is None  # !matches


def run(rule, events):
    """The set of event ids the rule alerts on (deterministic)."""
    hits = [e for e in events if all(clause_holds(e, c) for c in rule.wheres)]
    if not rule.count:
        return {e["id"] for e in hits}
    field, n, secs = rule.count
    groups = {}
    for e in hits:
        groups.setdefault(_value(e, field), []).append(e)
    out = set()
    for g in groups.values():
        g.sort(key=lambda e: (e["ts"], e["id"]))
        j = 0
        for i in range(len(g)):
            while g[i]["ts"] - g[j]["ts"] > secs:
                j += 1
            if i - j + 1 >= n:
                out.update(x["id"] for x in g[j:i + 1])
    return out


def explain(rule, events, event_id):
    """Lines explaining why one event did or did not alert."""
    e = next((x for x in events if x["id"] == event_id), None)
    if e is None:
        return [f"no event with id {event_id}"]
    lines = [f"event {event_id}" + (f"  (rule: {rule.title})" if rule.title else "")]
    ok = True
    for c in rule.wheres:
        h = clause_holds(e, c)
        ok &= h
        shown = c[2] if not isinstance(c[2], list) else ",".join(c[2])
        lines.append(f"  line {c[4]}: {c[0]} {c[1]} {shown}  →  {'yes' if h else 'no'}  (value: {_value(e, c[0])[:80]!r})")
    if not ok:
        lines.append("  → no alert: a where clause does not hold")
        return lines
    if rule.count:
        field, n, secs = rule.count
        key = _value(e, field)
        same = sorted((x for x in events if _value(x, field) == key and all(clause_holds(x, c) for c in rule.wheres)), key=lambda x: x["ts"])
        # The fullest window of <secs> seconds that contains this event.
        best = max((sum(1 for z in same if y["ts"] <= z["ts"] <= y["ts"] + secs) for y in same if y["ts"] <= e["ts"] <= y["ts"] + secs), default=0)
        alerted = event_id in run(rule, events)
        lines.append(f"  threshold: {len(same)} matching events with {field}={key!r}; up to {best} within {secs}s of this one; need {n}")
        lines.append("  → alert" if alerted else "  → no alert: below the threshold")
    else:
        lines.append("  → alert")
    return lines


def completion_code(ids):
    return "MOBSEC{det_" + hashlib.sha256(",".join(sorted(ids)).encode()).hexdigest()[:16] + "}"


def score(alerts, attack):
    return {"tp": len(alerts & attack), "fp": len(alerts - attack), "fn": len(attack - alerts)}


def main(argv):
    if len(argv) < 3 or argv[1] not in ("run", "explain", "live", "check"):
        print(__doc__)
        return 2
    try:
        rule = load_rule(argv[2])
        need_ts = rule.count is not None
        if argv[1] == "run":
            for i in sorted(run(rule, load_log(argv[3], need_ts))):
                print(i)
        elif argv[1] == "explain":
            for line in explain(rule, load_log(argv[3], need_ts), argv[4]):
                print(line)
        elif argv[1] == "live":
            ids = run(rule, load_log(argv[3], need_ts))
            print(f"alerts on {os.path.basename(argv[3])}: {len(ids)}" + ("" if ids else "  (the rule does not fire)"))
        else:
            d = argv[3] if len(argv) > 3 else "."
            dev = load_log(os.path.join(d, "dev.jsonl"), need_ts)
            with open(os.path.join(d, "dev_labels.txt"), encoding="utf-8") as f:
                attack = {l.strip() for l in f if l.strip()}
            got = run(rule, dev)
            s = score(got, attack)
            print(f"dev set: {len(dev)} events, {len(attack)} attack events")
            print(f"  true positives {s['tp']}   false positives {s['fp']}   missed {s['fn']}")
            for i in sorted(got - attack)[:5]:
                print(f"  false positive: {i}   (python3 mdetect.py explain {argv[2]} {os.path.join(d, 'dev.jsonl')} {i})")
            for i in sorted(attack - got)[:5]:
                print(f"  missed: {i}")
            test = run(rule, load_log(os.path.join(d, "test.jsonl"), need_ts))
            print(f"test set (held out, unlabelled): {len(test)} alerts")
            print(f"completion code: {completion_code(test)}")
            print("It is accepted only if every test alert is an attack event and none is missed.")
    except (RuleError, LogError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    except (FileNotFoundError, IndexError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
