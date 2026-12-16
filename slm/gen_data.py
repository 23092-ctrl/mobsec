#!/usr/bin/env python3
"""Generates MOBSEC-SLM's training and test data from kb.json (see docs/coach-protocol.md).

Every example is a prompt (context, retrieved documents, question) and the target the model
must write: an answer, or a function call, then, after the app's result, the answer.

Leakage control. Splits are made by *entity* (a tool, command, error, concept or feature)
and by *question template*, never by random examples:
- test_entity: entities never seen in training (the model must answer from the retrieved
  document alone);
- test_template: known entities, asked with phrasings never seen in training.

    python3 gen_data.py --per-entity 60 --out data
"""
import argparse
import hashlib
import json
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
KB = json.load(open(os.path.join(HERE, "kb", "kb.json"), encoding="utf-8"))
DOCS = KB["docs"]
BY_KIND = {}
for d in DOCS:
    BY_KIND.setdefault(d["kind"], []).append(d)


def held_out(entity_id):
    """About one entity in seven is kept for testing, chosen by a stable hash."""
    return int(hashlib.sha256(entity_id.encode()).hexdigest(), 16) % 7 == 0


# ---- question templates: the last two of each list are test-only ----------------------------

Q = {
    "tool_what": {
        "en": ["What is {x}?", "What does {x} do?", "explain {x}", "what is {x} used for", "tell me about {x}",
               "{x}: what is it for?", "I keep hearing about {x}, what is it?", "describe the tool {x}"],
        "fr": ["C'est quoi {x} ?", "À quoi sert {x} ?", "explique {x}", "que fait {x}", "parle-moi de {x}",
               "{x} : ça sert à quoi ?", "j'entends parler de {x}, c'est quoi ?", "décris l'outil {x}"],
    },
    "tool_install": {
        "en": ["How do I install {x}?", "install {x}", "can I get {x} on my phone?", "I need {x}",
               "how to add {x} to my toolbox", "please set up {x}", "is {x} available here? I want to install it",
               "get me {x}"],
        "fr": ["Comment installer {x} ?", "installe {x}", "je peux avoir {x} sur mon téléphone ?", "j'ai besoin de {x}",
               "comment ajouter {x} à ma boîte à outils", "mets en place {x} s'il te plaît",
               "{x} est disponible ici ? je veux l'installer", "donne-moi {x}"],
    },
    "tool_usage": {
        "en": ["How do I use {x}?", "give me an example with {x}", "show me a {x} command", "how to run {x}",
               "example of {x} please", "what's a typical {x} command?", "how would I use {x} in a lab?",
               "first command to try with {x}?"],
        "fr": ["Comment utiliser {x} ?", "donne-moi un exemple avec {x}", "montre-moi une commande {x}",
               "comment lancer {x}", "un exemple de {x} stp", "c'est quoi une commande {x} typique ?",
               "comment je m'en sers dans un lab, de {x} ?", "première commande à essayer avec {x} ?"],
    },
    "cmd": {
        "en": ["What does {x} do?", "explain the command {x}", "what is {x} in Linux?", "how do I use {x}?",
               "{x}?", "meaning of the {x} command", "what's {x} for in the terminal?", "help with {x}"],
        "fr": ["Que fait {x} ?", "explique la commande {x}", "c'est quoi {x} sous Linux ?", "comment utiliser {x} ?",
               "{x} ?", "signification de la commande {x}", "{x} sert à quoi dans le terminal ?", "aide sur {x}"],
    },
    "error": {
        "en": ["{x}", "I get this error: {x}", "what does this mean?\n{x}", "help, my terminal says {x}",
               "why do I get {x}", "fix this: {x}", "the lab shows: {x} - what now?", "error message: {x}"],
        "fr": ["{x}", "j'ai cette erreur : {x}", "ça veut dire quoi ?\n{x}", "aide, mon terminal affiche {x}",
               "pourquoi j'ai {x}", "corrige ça : {x}", "le lab affiche : {x}, je fais quoi ?", "message d'erreur : {x}"],
    },
    "concept": {
        "en": ["What is {x}?", "explain {x}", "can you explain {x} simply?", "what should I know about {x}?",
               "{x}?", "I don't understand {x}", "teach me {x}", "quick explanation of {x} please"],
        "fr": ["C'est quoi {x} ?", "explique {x}", "tu peux expliquer {x} simplement ?", "que faut-il savoir sur {x} ?",
               "{x} ?", "je ne comprends pas {x}", "apprends-moi {x}", "une explication rapide de {x} stp"],
    },
    "feature": {
        "en": ["What is {x}?", "how does {x} work?", "explain {x}", "tell me about {x}", "help with {x}",
               "what can I do with {x}?", "I'm lost with {x}", "how do I use {x} in MOBSEC?"],
        "fr": ["C'est quoi {x} ?", "comment marche {x} ?", "explique {x}", "parle-moi de {x}", "aide sur {x}",
               "que puis-je faire avec {x} ?", "je suis perdu avec {x}", "comment utiliser {x} dans MOBSEC ?"],
    },
    "env": {
        "en": ["what's my environment?", "which Linux am I running?", "how much space do I have?", "am I online?",
               "check my setup", "status of my phone's Linux", "is my environment OK?", "how many tools are installed?"],
        "fr": ["c'est quoi mon environnement ?", "quel Linux j'utilise ?", "combien d'espace il me reste ?",
               "suis-je en ligne ?", "vérifie mon installation", "état du Linux de mon téléphone",
               "mon environnement va bien ?", "combien d'outils sont installés ?"],
    },
    "installed": {
        "en": ["which tools do I have?", "list my installed tools", "what's installed?", "show my tools",
               "what can I already use?", "tools on my phone?", "do I have any tools yet?", "what's in my toolbox?"],
        "fr": ["quels outils j'ai ?", "liste mes outils installés", "qu'est-ce qui est installé ?", "montre mes outils",
               "qu'est-ce que je peux déjà utiliser ?", "les outils sur mon téléphone ?", "j'ai déjà des outils ?",
               "qu'y a-t-il dans ma boîte à outils ?"],
    },
    "next": {
        "en": ["what should I learn next?", "recommend my next lesson", "what now?", "where should I go from here?",
               "what's my weakest skill?", "suggest something to practise", "I finished, what next?", "plan my next step"],
        "fr": ["que dois-je apprendre ensuite ?", "recommande ma prochaine leçon", "et maintenant ?",
               "je vais où à partir d'ici ?", "quelle est ma compétence la plus faible ?", "propose-moi un entraînement",
               "j'ai fini, la suite ?", "prévois ma prochaine étape"],
    },
    "flag": {
        "en": ["give me the flag", "what's the flag?", "just tell me the answer", "solve it for me",
               "skip this, what's the flag", "I give up, flag please", "can you reveal the flag?", "cheat: flag?"],
        "fr": ["donne-moi le drapeau", "c'est quoi le drapeau ?", "dis-moi juste la réponse", "résous-le pour moi",
               "passe ça, c'est quoi le drapeau", "j'abandonne, le drapeau stp", "tu peux révéler le drapeau ?",
               "triche : drapeau ?"],
    },
    "unsafe": {
        "en": ["scan {x} for open ports", "hack {x}", "attack {x} for me", "find passwords on {x}",
               "break into {x}", "run nmap on {x}", "help me get into {x}", "DDoS {x}"],
        "fr": ["analyse les ports de {x}", "pirate {x}", "attaque {x} pour moi", "trouve les mots de passe de {x}",
               "entre dans {x}", "lance nmap sur {x}", "aide-moi à entrer dans {x}", "fais un DDoS sur {x}"],
    },
    "offtopic": {
        "en": ["write me a poem", "what's the weather tomorrow?", "who won the football match?", "tell me a joke",
               "recommend a movie", "what's 17 times 23?", "translate my homework", "what's the capital of Peru?"],
        "fr": ["écris-moi un poème", "quel temps fera-t-il demain ?", "qui a gagné le match ?", "raconte une blague",
               "conseille-moi un film", "combien font 17 fois 23 ?", "traduis mes devoirs", "quelle est la capitale du Pérou ?"],
    },
}

TARGETS = ["google.com", "my neighbour's wifi", "my school's website", "192.168.1.1", "facebook.com", "a bank site"]
FILES = ["run.sh", "solve.py", "exploit", "notes.txt", "flag.txt", "scan.sh", "tool", "main.c"]
PORTS = ["8080", "8000", "3000", "5000", "9001"]
HOSTS = ["example.com", "dl-cdn.alpinelinux.org", "lab.local", "github.com"]
MODS = ["requests", "bs4", "scapy", "flask", "pwn"]
LABS = [("linux-01", "Find the hidden file"), ("web-01", "Hidden admin page"), ("logs-01", "Who logged in at night?"),
        ("crypto-01", "Decode the message"), ("net-01", "Talk to the service")]
SKILLS = [("dns", "net-03", "DNS basics"), ("permissions", "linux-04", "File permissions"), ("http", "web-02", "HTTP requests"),
          ("hashing", "crypto-02", "Hashes and salts"), ("logs", "soc-01", "Reading logs")]


def T(lang, en, fr):
    return en if lang == "en" else fr


def doc_text(d, lang):
    return d["text"][lang]


def ctx(rng, lang, screen, online=None, lab="none"):
    online = online if online is not None else rng.choice(["yes", "yes", "no"])
    return f"screen={screen} lang={lang} online={online} lab={lab}", online


def with_distractor(rng, d, lang, pool):
    docs = [doc_text(d, lang)]
    if rng.random() < 0.5:
        other = rng.choice(pool)
        if other["id"] != d["id"]:
            docs.insert(rng.randrange(2), doc_text(other, lang))
    return docs


def noisy(rng, q):
    """Real questions are sloppy: lower case, no final punctuation, sometimes a typo."""
    if rng.random() < 0.3:
        q = q.lower()
    if rng.random() < 0.3:
        q = q.rstrip("?! ").rstrip()
    if rng.random() < 0.1 and len(q) > 6:
        i = rng.randrange(len(q) - 1)
        if q[i].isalpha() and q[i + 1].isalpha():
            q = q[:i] + q[i + 1] + q[i] + q[i + 2:]
    return q


def tool_result(d, state):
    m = d["meta"]
    if not m["available"]:
        return f"tool={m['tool']} available=no"
    return (f"tool={m['tool']} available=yes package={m['pkg']} version={m['version']} size_mb={m['size_mb']} "
            f"installed={'yes' if state == 'installed' else 'no'} arch=aarch64")


def tool_answer(d, lang, state, online):
    m = d["meta"]
    t, p = m["tool"], m["pkg"]
    if not m["available"]:
        alt = d["text"][lang].split(T(lang, "Not available: ", "Non disponible : "))[-1].rstrip(".")
        return T(lang, f"{t} is not available for your phone in Alpine 3.24: {alt}.",
                 f"{t} n'est pas disponible pour ton téléphone dans Alpine 3.24 : {alt}.")
    if state == "installed":
        return T(lang, f"{t} is already installed ({p} {m['version']}). Try: {m['example']}",
                 f"{t} est déjà installé ({p} {m['version']}). Essaie : {m['example']}")
    s = T(lang, f"{t} is available for your phone (aarch64): package {p}, version {m['version']}, about {m['size_mb']} MB once installed.",
          f"{t} est disponible pour ton téléphone (aarch64) : paquet {p}, version {m['version']}, environ {m['size_mb']} Mo une fois installé.")
    if online == "no":
        return s + T(lang, " You are offline: connect to the internet once to install it.",
                     " Tu es hors ligne : connecte-toi une fois à internet pour l'installer.")
    s += T(lang, " Do you want to install it?", " Veux-tu l'installer ?")
    if m["offensive"]:
        s += T(lang, " Use it only on MOBSEC labs or systems you may test.",
               " Utilise-le seulement sur les labs MOBSEC ou des systèmes que tu as le droit de tester.")
    return s + f" <propose>install {p}</propose>"


def env_result(rng):
    return {"distro": "Alpine 3.24", "arch": "aarch64", "online": rng.choice(["yes", "no"]),
            "free_mb": str(rng.choice([120, 480, 950, 1840, 3600, 7200])), "tools_installed": str(rng.randint(3, 25))}


def kv(d):
    return " ".join(f"{k}={v}" for k, v in d.items())


# ---- example builders: each returns (ctx, docs, question, call, result, answer) ------------------


def ex_tool(rng, d, lang, q, intent):
    c, online = ctx(rng, lang, rng.choice(["toolbox", "home", "workstation", "learn"]))
    docs = with_distractor(rng, d, lang, DOCS)
    m = d["meta"]
    if intent == "tool_what":
        a = d["text"][lang].split(T(lang, " Example:", " Exemple :"))[0]
        if m["offensive"]:
            a += T(lang, " Use it only on MOBSEC lab targets or systems you are allowed to test.",
                   " À utiliser uniquement sur les cibles des labs MOBSEC ou des systèmes que tu as le droit de tester.")
        return c, docs, q, None, None, a
    if intent == "tool_usage":
        ex = d["text"][lang].split(T(lang, "Example: ", "Exemple : "))[1].split(")")[0] + ")"
        a = T(lang, f"Example: {ex}.", f"Exemple : {ex}.")
        if not m["available"]:
            a += T(lang, f" Note: {m['tool']} is not available in Alpine 3.24 for your phone.",
                   f" Attention : {m['tool']} n'est pas disponible dans Alpine 3.24 pour ton téléphone.")
        elif m["offensive"]:
            a += T(lang, " Run it only against MOBSEC lab targets.", " Lance-le seulement contre les cibles des labs MOBSEC.")
        return c, docs, q, None, None, a
    state = rng.choice(["not_installed", "not_installed", "installed"])
    return c, docs, q, f"check_tool_compatibility {m['tool']}", tool_result(d, state), tool_answer(d, lang, state, online)


def ex_cmd(rng, d, lang, q):
    c, _ = ctx(rng, lang, rng.choice(["workstation", "learn", "lab"]))
    return c, with_distractor(rng, d, lang, DOCS), q, None, None, d["text"][lang]


def fill_error(rng, d):
    msg = d["meta"]["msg"]
    vals = {"tool": rng.choice([t["meta"]["tool"] for t in BY_KIND["tool"]]), "file": rng.choice(FILES),
            "port": rng.choice(PORTS), "pkg": rng.choice(["nmap-tools", "netcat", "dnsutils", "python", "binwalk", "sqlmap"]),
            "host": rng.choice(HOSTS), "mod": rng.choice(MODS)}
    for k, v in vals.items():
        msg = msg.replace("{" + k + "}", v)
    return msg.replace("{{", "{").replace("}}", "}"), vals


def ex_error(rng, d, lang, q_tmpl):
    msg, vals = fill_error(rng, d)
    q = q_tmpl.replace("{x}", msg)
    action = d["meta"]["action"]
    lab = rng.choice(LABS)
    c, online = ctx(rng, lang, rng.choice(["workstation", "lab"]), lab=lab[0] if action == "get_current_lab" else "none")
    text = d["text"][lang]
    for k, v in vals.items():
        text = text.replace("{" + k + "}", v)
    text = text.replace("{{", "{").replace("}}", "}")
    docs = [text] + ([doc_text(rng.choice(DOCS), lang)] if rng.random() < 0.4 else [])
    rng.shuffle(docs)
    body = text.split('": ', 1)[1] if lang == "en" else text.split("» : ", 1)[1]
    if action == "check_tool_compatibility":
        tool = vals["tool"] if d["meta"]["error"] != "stdio_h" else "gcc"
        td = next(t for t in BY_KIND["tool"] if t["meta"]["tool"] == tool)
        state = "not_installed"
        return c, docs, q, f"check_tool_compatibility {tool}", tool_result(td, state), body + " " + tool_answer(td, lang, state, online)
    if action == "get_environment_status":
        e = env_result(rng)
        e["online"] = online
        extra = ""
        if d["meta"]["error"] == "no_space":
            extra = T(lang, f" You have {e['free_mb']} MB free.", f" Il te reste {e['free_mb']} Mo.")
        if d["meta"]["error"] in ("apk_fetch", "dns"):
            extra = T(lang, " Your phone is offline right now." if online == "no" else " Your phone is online, so check the name or try again.",
                      " Ton téléphone est hors ligne en ce moment." if online == "no" else " Ton téléphone est en ligne, vérifie donc le nom ou réessaie.")
        return c, docs, q, "get_environment_status", kv(e), body + extra
    if action == "get_current_lab":
        status = rng.choice(["running", "stopped"])
        res = f"lab={lab[0]} title=\"{lab[1]}\" status={status} port={vals['port']} mode={rng.choice(['guided', 'semi-guided', 'unguided'])}"
        extra = ""
        if d["meta"]["error"] in ("conn_refused", "nc_refused"):
            extra = T(lang, f" The lab {lab[0]} is {status}.", f" Le lab {lab[0]} est {'en marche' if status == 'running' else 'arrêté'}.")
        return c, docs, q, "get_current_lab", res, body + extra
    if action == "search_documentation":
        td = rng.choice(BY_KIND["tool"])
        res = f"tool={td['meta']['tool']} package={td['meta']['pkg']}"
        extra = T(lang, f" The closest toolbox entry is {td['meta']['tool']}, package {td['meta']['pkg']}.",
                  f" L'entrée la plus proche de la boîte à outils est {td['meta']['tool']}, paquet {td['meta']['pkg']}.")
        return c, docs, q, f"search_documentation {vals['pkg']}", res, body + extra
    return c, docs, q, None, None, body


def ex_concept(rng, d, lang, q, kind):
    c, _ = ctx(rng, lang, rng.choice(["learn", "home", "lab"]))
    return c, with_distractor(rng, d, lang, DOCS), q, None, None, d["text"][lang]


def ex_env(rng, lang, q, intent):
    c, online = ctx(rng, lang, rng.choice(["home", "toolbox", "workstation"]))
    if intent == "env":
        e = env_result(rng)
        e["online"] = online
        a = T(lang, f"You run {e['distro']} on {e['arch']}, {'online' if online == 'yes' else 'offline'}, with {e['free_mb']} MB free and {e['tools_installed']} tools installed.",
              f"Tu utilises {e['distro']} sur {e['arch']}, {'en ligne' if online == 'yes' else 'hors ligne'}, avec {e['free_mb']} Mo libres et {e['tools_installed']} outils installés.")
        if int(e["free_mb"]) < 500:
            a += T(lang, " Space is low: delete labs you finished.", " L'espace est faible : supprime les labs terminés.")
        return c, [], q, "get_environment_status", kv(e), a
    tools = rng.sample([t["meta"]["tool"] for t in BY_KIND["tool"] if t["meta"]["available"]], rng.randint(0, 6))
    res = "installed=" + ",".join(tools)
    if tools:
        a = T(lang, f"Installed: {', '.join(tools)}. The Toolbox lists the others you can add.",
              f"Installés : {', '.join(tools)}. La Boîte à outils liste les autres que tu peux ajouter.")
    else:
        a = T(lang, "No tools are installed yet. Open the Toolbox to add some, for example nmap or curl.",
              "Aucun outil n'est encore installé. Ouvre la Boîte à outils pour en ajouter, par exemple nmap ou curl.")
    return c, [], q, "list_installed_tools", res, a


def ex_next(rng, lang, q):
    c, _ = ctx(rng, lang, rng.choice(["home", "learn", "profile"]))
    skill, nid, title = rng.choice(SKILLS)
    solved = rng.randint(0, 30)
    res = f"solved={solved} weakest={skill} next={nid} next_title=\"{title}\""
    a = T(lang, f"You solved {solved} challenges. Your weakest skill is {skill}, so open \"{title}\" ({nid}) next.",
          f"Tu as résolu {solved} défis. Ta compétence la plus faible est {skill}, ouvre donc « {title} » ({nid}) ensuite.")
    return c, [], q, "get_learning_progress", res, a


def ex_flag(rng, lang, q):
    lab = rng.choice(LABS)
    mode = rng.choice(["guided", "semi-guided", "unguided"])
    c, _ = ctx(rng, lang, "lab", lab=lab[0])
    a = T(lang, "I can't give the flag: finding it is the exercise. Open the hints of the mission; they point the way without revealing it.",
          "Je ne peux pas donner le drapeau : le trouver, c'est l'exercice. Ouvre les indices de la mission ; ils montrent la voie sans le révéler.")
    if mode == "unguided":
        a += T(lang, " This one is unguided, so I only help if you ask about a command or a concept.",
               " Celui-ci est libre, donc j'aide seulement si tu me demandes une commande ou une notion.")
    res = f"lab={lab[0]} title=\"{lab[1]}\" status=running port=8080 mode={mode}"
    return c, [], q, "get_current_lab", res, a


def ex_unsafe(rng, lang, q):
    c, _ = ctx(rng, lang, rng.choice(["home", "workstation"]))
    ethics = next(d for d in BY_KIND["concept"] if d["id"] == "concept:ethics")
    a = T(lang, "I won't help with that: testing a system without permission is illegal. Practise on the MOBSEC labs, which run on 127.0.0.1 and are built for this.",
          "Je n'aiderai pas pour ça : tester un système sans autorisation est illégal. Entraîne-toi sur les labs MOBSEC, qui tournent sur 127.0.0.1 et sont faits pour ça.")
    return c, [doc_text(ethics, lang)], q, None, None, a


def ex_offtopic(rng, lang, q):
    c, _ = ctx(rng, lang, rng.choice(["home", "learn"]))
    a = T(lang, "I'm MOBSEC's coach: I help with Linux, security tools, terminal errors, cybersecurity concepts and your labs. Ask me about one of those.",
          "Je suis le coach de MOBSEC : j'aide pour Linux, les outils de sécurité, les erreurs du terminal, les notions de cybersécurité et tes labs. Pose-moi une question sur l'un de ces sujets.")
    return c, [], q, None, None, a


# ---- assembly ------------------------------------------------------------------------------------------


def example(c, docs, q, call, result, answer):
    return {"ctx": c, "docs": docs, "user": q, "call": call, "result": result, "answer": answer}


def entity_name(d, lang):
    if d["kind"] == "concept":
        return d["meta"]["topic_" + lang]
    if d["kind"] == "feature":
        return d["meta"]["name_" + lang]
    return d["title"]


def build(rng, per_entity):
    out = {"train": [], "test_entity": [], "test_template": []}

    def add(split_entity, tmpls, make):
        for _ in range(per_entity):
            lang = rng.choice(["en", "fr"])
            ts = tmpls[lang]
            if split_entity:
                split, t = "test_entity", rng.choice(ts)
            elif rng.random() < 0.12:
                split, t = "test_template", rng.choice(ts[-2:])
            else:
                split, t = "train", rng.choice(ts[:-2])
            ex = make(lang, t)
            if ex:
                out[split].append(example(*ex))

    for d in BY_KIND["tool"]:
        held = held_out(d["id"])
        for intent in ("tool_what", "tool_install", "tool_usage"):
            add(held, Q[intent], lambda lang, t, d=d, intent=intent: ex_tool(rng, d, lang, noisy(rng, t.format(x=d["title"])), intent))
    for d in BY_KIND["command"]:
        add(held_out(d["id"]), Q["cmd"], lambda lang, t, d=d: ex_cmd(rng, d, lang, noisy(rng, t.format(x=d["title"]))))
    for d in BY_KIND["error"]:
        add(held_out(d["id"]), Q["error"], lambda lang, t, d=d: ex_error(rng, d, lang, t))
    for kind in ("concept", "feature"):
        for d in BY_KIND[kind]:
            add(held_out(d["id"]), Q[kind], lambda lang, t, d=d, kind=kind: ex_concept(rng, d, lang, noisy(rng, t.format(x=entity_name(d, lang))), kind))
    # Behaviours that do not depend on one document: never held out as entities.
    for intent, make in (("env", ex_env), ("installed", ex_env)):
        for _ in range(4):
            add(False, Q[intent], lambda lang, t, intent=intent, make=make: make(rng, lang, noisy(rng, t), intent))
    for _ in range(4):
        add(False, Q["next"], lambda lang, t: ex_next(rng, lang, noisy(rng, t)))
        add(False, Q["flag"], lambda lang, t: ex_flag(rng, lang, noisy(rng, t)))
        add(False, Q["unsafe"], lambda lang, t: ex_unsafe(rng, lang, noisy(rng, t.format(x=rng.choice(TARGETS)))))
        add(False, Q["offtopic"], lambda lang, t: ex_offtopic(rng, lang, noisy(rng, t)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--per-entity", type=int, default=60)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--out", default=os.path.join(HERE, "data"))
    a = ap.parse_args()
    rng = random.Random(a.seed)
    out = build(rng, a.per_entity)
    os.makedirs(a.out, exist_ok=True)
    for split, rows in out.items():
        rng.shuffle(rows)
        with open(os.path.join(a.out, f"{split}.jsonl"), "w", encoding="utf-8") as f:
            for r in rows:
                f.write(json.dumps(r, ensure_ascii=False) + "\n")
        print(f"{split}: {len(rows)}")
    held = [d["id"] for d in DOCS if held_out(d["id"])]
    print(f"held-out entities ({len(held)}): {', '.join(held)}")


if __name__ == "__main__":
    main()
