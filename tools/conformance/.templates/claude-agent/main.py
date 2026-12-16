'''demo — agent Claude minimal avec appel d'outils.

Clé : export ANTHROPIC_API_KEY=... (ou .mobcode/env). Modèle : MODEL (défaut ci-dessous).
'''

import json
import os
import pathlib
import sys

import anthropic

MODEL = os.environ.get("MODEL", "claude-sonnet-5-5")
ROOT = pathlib.Path(".").resolve()

TOOLS = [
    {
        "name": "list_files",
        "description": "Liste les fichiers d'un dossier du projet (chemin relatif).",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]},
    },
    {
        "name": "read_file",
        "description": "Lit un fichier texte du projet (chemin relatif).",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]},
    },
]


def safe(path: str) -> pathlib.Path:
    p = (ROOT / path).resolve()
    if ROOT not in p.parents and p != ROOT:
        raise ValueError("chemin hors du projet")
    return p


def run_tool(name: str, args: dict) -> str:
    try:
        if name == "list_files":
            return "\n".join(sorted(str(p.relative_to(ROOT)) for p in safe(args["path"]).iterdir()))
        if name == "read_file":
            return safe(args["path"]).read_text(errors="replace")[:20000]
    except Exception as e:  # the model sees the error and can adapt
        return f"Erreur : {e}"
    return f"Outil inconnu : {name}"


def main() -> None:
    client = anthropic.Anthropic()
    question = " ".join(sys.argv[1:]) or "Décris ce projet en trois phrases."
    messages = [{"role": "user", "content": question}]
    while True:
        reply = client.messages.create(model=MODEL, max_tokens=2048, tools=TOOLS, messages=messages)
        messages.append({"role": "assistant", "content": reply.content})
        calls = [b for b in reply.content if b.type == "tool_use"]
        for b in reply.content:
            if b.type == "text":
                print(b.text)
        if reply.stop_reason != "tool_use":
            break
        results = []
        for c in calls:
            print(f"🔧 {c.name}({json.dumps(c.input, ensure_ascii=False)})")
            results.append({"type": "tool_result", "tool_use_id": c.id, "content": run_tool(c.name, c.input)})
        messages.append({"role": "user", "content": results})


if __name__ == "__main__":
    main()
