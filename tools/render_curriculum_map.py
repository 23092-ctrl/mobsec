#!/usr/bin/env python3
"""Renders curriculum/specializations.json into reports/MOBSEC_PRO_CURRICULUM_MAP.md."""
import json, os
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
d = json.load(open(os.path.join(ROOT, "curriculum", "specializations.json"), encoding="utf-8"))
ENV = {"android": "Android app", "alpine": "app's Alpine Linux", "emulator": "emulator / test app", "static": "static artifacts",
       "synthetic": "synthetic simulation", "isolated": "isolated lab needed", "external": "optional external lab"}
L = ["# MOBSEC professional curriculum map", "",
     "Generated from `curriculum/specializations.json` (internal taxonomy, never shown inside unguided cases) by "
     "`tools/render_curriculum_map.py`. Status: **implemented** = complete track units, tested; **partial** = some labs or lessons "
     "exist; **planned** = mapped only.", "",
     "Environment codes: " + "; ".join(f"`{k}` {v}" for k, v in ENV.items()) + ".", "",
     "Simulations and synthetic data teach the reasoning and the tools; they are **not** equivalent to an assessment of a real "
     "enterprise. Offensive practice uses only intentionally vulnerable local services or isolated, authorised labs.", "",
     "## Overview", "", "| Specialization | Side | Status | Environments | Offline on the phone |", "|---|---|---|---|---|"]
for s in d["specializations"]:
    L.append(f"| {s['name']} | {s['side']} | {s['status']} | {', '.join('`'+e+'`' for e in s['environments'])} | {s['offline']} |")
counts = {k: sum(1 for s in d['specializations'] if s['status'] == k) for k in ('implemented', 'partial', 'planned')}
L += ["", f"Implemented {counts['implemented']}, partial {counts['partial']}, planned {counts['planned']} (of {len(d['specializations'])}).", "",
      "## Purple team and integrated scenarios", "", "| Scenario | Status | Combines | Environments | Note |", "|---|---|---|---|---|"]
for p in d["purple"]:
    L.append(f"| {p['name']} | {p['status']} | {', '.join(p['parts'])} | {', '.join(p['environments'])} | {p['notes']} |")
L += ["", "## Next implementation order", "", "After the SOC analyst and detection engineering tracks:", ""]
names = {s['id']: s['name'] for s in d['specializations']}
L += [f"{i}. {names[x]}" for i, x in enumerate(d["next"], 1)]
L += ["", "Purple scenarios follow once both their offensive and defensive halves exist.", ""]
for side in ("offensive", "defensive"):
    L += [f"## {side.capitalize()} specializations", ""]
    for s in d["specializations"]:
        if s["side"] != side:
            continue
        def li(k):
            return "; ".join(s[k]) if s[k] else "—"
        L += [f"### {s['name']} ({s['status']})", "",
              f"- **Competencies:** {li('competencies')}", f"- **Prerequisites:** {li('prerequisites')}",
              f"- **Existing MOBSEC content:** {li('existing')}", f"- **Missing:** {li('missing')}",
              f"- **Lessons:** {li('lessons')}", f"- **Guided:** {li('guided')}", f"- **Unguided:** {li('unguided')}", f"- **Mixed:** {li('mixed')}",
              f"- **Assessment:** {li('assessment')}", f"- **Artifacts and tools:** {li('artifacts')}",
              f"- **Environment:** {', '.join(ENV[e] for e in s['environments'])}. Offline: {s['offline']}."]
        if s["notes"]:
            L.append(f"- **Note:** {s['notes']}")
        L.append("")
open(os.path.join(ROOT, "reports", "MOBSEC_PRO_CURRICULUM_MAP.md"), "w", encoding="utf-8").write("\n".join(L))
print("written", len(L), "lines")
