#!/usr/bin/env python3
"""Checks a MOBSEC learning receipt offline. Standard library only.

    python3 tools/verify_receipt.py mobsec-receipt-2026-12-18.json

Prints VALID or INVALID and exits 0 only for a valid receipt (1 invalid, 2 unreadable).

What VALID means: the payload is exactly what the app exported; nothing was changed afterwards
without recomputing the hash. What it does NOT mean: that the app made it, or who the learner is.
There is no secret key, so anyone who edits the payload can also recompute the SHA-256. This is
an integrity check, not a signature or a certificate.

Canonical JSON, the same rules as app/lib/mobsec/receipt.dart:
1. UTF-8 bytes, non-ASCII characters written as they are (ensure_ascii=False).
2. Object keys sorted by code point, at every level (sort_keys=True).
3. No whitespace: separators "," and ":".
4. Only strings, non-negative integers, objects and arrays: no floats, booleans or null.
5. version is 1; ids match ID, the device id matches DEVICE, so no string needs escaping.
6. "solved" is sorted by id, with unique ids.
7. The SHA-256 covers the payload only, never the "sha256" field.
"""
import hashlib
import json
import re
import sys
from datetime import datetime, timezone

VERSION = 1
ID = re.compile(r"^[a-z0-9][a-z0-9_-]{0,63}$")
DEVICE = re.compile(r"^[0-9a-f]{32}$")
HEX64 = re.compile(r"^[0-9a-f]{64}$")


def canonical(payload):
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def is_count(v):
    return type(v) is int and v >= 0  # bool is not int here


def schema_errors(receipt):
    """Everything wrong with the receipt's shape, as messages (empty when the shape is valid)."""
    e = []
    if not isinstance(receipt, dict) or set(receipt) != {"payload", "sha256"}:
        return ['the file must be an object with exactly "payload" and "sha256"']
    if not isinstance(receipt["sha256"], str) or not HEX64.match(receipt["sha256"]):
        e.append("sha256 must be 64 lowercase hex characters")
    p = receipt["payload"]
    fields = {"version", "device", "solved", "skills", "hints", "wrong"}
    if not isinstance(p, dict):
        return e + ["payload must be an object"]
    if set(p) != fields:
        missing, extra = fields - set(p), set(p) - fields
        return e + [f"payload fields: missing {sorted(missing)}, unexpected {sorted(extra)}"]
    if p["version"] != VERSION or type(p["version"]) is not int:
        e.append(f"unsupported version {p['version']!r} (this verifier reads version {VERSION})")
    if not isinstance(p["device"], str) or not DEVICE.match(p["device"]):
        e.append("device must be 32 lowercase hex characters")
    solved = p["solved"]
    if not isinstance(solved, list):
        e.append("solved must be a list")
    else:
        ids = []
        for s in solved:
            if not isinstance(s, dict) or set(s) != {"id", "ts"} or not isinstance(s["id"], str) or not ID.match(s["id"]) or not is_count(s["ts"]):
                e.append(f"bad solved entry: {s!r}")
            else:
                ids.append(s["id"])
        if ids != sorted(ids) or len(ids) != len(set(ids)):
            e.append("solved must be sorted by id, without duplicates")
    for name in ("hints", "wrong"):
        m = p[name]
        if not isinstance(m, dict) or not all(isinstance(k, str) and ID.match(k) and is_count(v) for k, v in m.items()):
            e.append(f"{name} must map lab ids to non-negative integers")
    sk = p["skills"]
    if not isinstance(sk, dict) or not all(
            isinstance(k, str) and ID.match(k) and isinstance(v, dict) and set(v) == {"pk", "n"} and is_count(v["pk"]) and v["pk"] <= 1000 and is_count(v["n"])
            for k, v in sk.items()):
        e.append('skills must map skill ids to {"pk": 0..1000, "n": count}')
    return e


def main(argv):
    if len(argv) != 2:
        print(__doc__.strip().splitlines()[2].strip())
        return 2
    try:
        raw = open(argv[1], "rb").read()
        receipt = json.loads(raw.decode("utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as ex:
        print(f"INVALID: cannot read the receipt ({ex})")
        return 2
    errors = schema_errors(receipt)
    if errors:
        print("INVALID: malformed receipt")
        for m in errors:
            print("  -", m)
        return 1
    p = receipt["payload"]
    digest = hashlib.sha256(canonical(p)).hexdigest()
    if digest != receipt["sha256"]:
        print("INVALID: the payload does not match its SHA-256 (it was changed after export)")
        print(f"  stated:   {receipt['sha256']}")
        print(f"  computed: {digest}")
        return 1
    print("VALID: the payload is unchanged since export (integrity only, not proof of identity)")
    print(f"  sha256  {digest}")
    print(f"  device  {p['device']} (random per-install id)")
    print(f"  labs solved: {len(p['solved'])}")
    for s in p["solved"]:
        when = datetime.fromtimestamp(s["ts"] / 1000, tz=timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
        extra = []
        if p["hints"].get(s["id"]):
            extra.append(f"{p['hints'][s['id']]} hint(s)")
        if p["wrong"].get(s["id"]):
            extra.append(f"{p['wrong'][s['id']]} wrong flag(s)")
        print(f"    {s['id']:<14} {when}" + (f"  ({', '.join(extra)})" if extra else ""))
    seen = {k: v for k, v in p["skills"].items() if v["n"] > 0}
    if seen:
        print("  skills (estimated mastery, observations):")
        for k, v in sorted(seen.items(), key=lambda kv: -kv[1]["pk"]):
            print(f"    {k:<14} {v['pk'] / 10:.1f}%  ({v['n']})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
