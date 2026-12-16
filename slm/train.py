#!/usr/bin/env python3
"""Trains MOBSEC-SLM from random weights: a small generative transformer (MajorBacAI's GPT
architecture, new configuration and weights) on the MOBSEC coach dataset.

Sequence: <bos> <ctx>…</ctx> <doc>…</doc>* <user>…</user> <sep> TARGET <eos>
TARGET is either the answer, or <call>…</call><result>…</result> then the answer. The loss
covers what the model must write (call, answer, <eos>), not the prompt or the app's result.

    python3 train.py tokenizer --data data/train.jsonl --vocab 4096          # → tokenizer.json
    python3 train.py train --data data --steps 8000 --ckpt ckpt.pt           # resumes; keeps best.pt (val_entity)
    python3 train.py export --ckpt best.pt --out mobsec-slm.mbai             # int8 for the app
"""
import argparse
import json
import math
import os
import random
import re
import struct
import time

import torch
import torch.nn.functional as F

from model import Config, Tutor
from tokenizer import BOS, EOS, PAD, SEP, Tokenizer, train as train_bpe

TAGS = ["<ctx>", "</ctx>", "<doc>", "</doc>", "<user>", "</user>", "<call>", "</call>",
        "<result>", "</result>", "<propose>", "</propose>"]
TAG_RE = re.compile("(" + "|".join(re.escape(t) for t in TAGS) + ")")


def plain_texts(row):
    """Every free text of a row, without tags, for training the BPE."""
    out = [row["ctx"], row["user"], *row["docs"], TAG_RE.sub(" ", row["answer"])]
    if row["call"]:
        out += [row["call"], row["result"]]
    return out


def encode(tok, text):
    """Text with tags: tags become their own token, the rest goes through BPE."""
    ids = []
    for part in TAG_RE.split(text):
        if not part:
            continue
        ids += [tok.id[part]] if part in TAGS else tok.encode(part)
    return ids


def sequence(tok, row):
    """(ids, loss mask): the mask is 1 on tokens the model must predict."""
    t = lambda s: tok.id[s]
    prompt = [BOS, t("<ctx>")] + encode(tok, row["ctx"]) + [t("</ctx>")]
    for d in row["docs"]:
        prompt += [t("<doc>")] + encode(tok, d) + [t("</doc>")]
    prompt += [t("<user>")] + encode(tok, row["user"]) + [t("</user>"), SEP]
    ids, mask = list(prompt), [0] * len(prompt)
    if row["call"]:
        call = [t("<call>")] + encode(tok, row["call"]) + [t("</call>")]
        res = [t("<result>")] + encode(tok, row["result"]) + [t("</result>")]
        ids += call + res
        mask += [1] * len(call) + [0] * len(res)
    ans = encode(tok, row["answer"]) + [EOS]
    ids += ans
    mask += [1] * len(ans)
    return ids, mask


def read(path):
    return [json.loads(l) for l in open(path, encoding="utf-8")]


def cmd_tokenizer(a):
    rows = read(a.data)
    texts = [x for r in rows for x in plain_texts(r)]
    tok = train_bpe(texts, a.vocab - len(TAGS))
    tok = Tokenizer(tok.vocab + TAGS, tok.merges)
    tok.save(a.tok)
    sample = texts[:5000]
    ratio = sum(len(x) for x in sample) / max(1, sum(len(tok.encode(x)) for x in sample))
    print(f"vocab {len(tok.vocab)} ({len(tok.merges)} merges), {ratio:.2f} chars/token → {a.tok}")


def load_split(tok, path, ctx):
    items, cut = [], 0
    for r in read(path):
        ids, mask = sequence(tok, r)
        if len(ids) > ctx:
            cut += 1
            continue
        items.append((ids, mask))
    return items, cut


def batch(items, device):
    t = max(len(s) for s, _ in items)
    x = torch.full((len(items), t), PAD, dtype=torch.long)
    y = torch.full((len(items), t), -100, dtype=torch.long)
    for i, (s, m) in enumerate(items):
        x[i, :len(s)] = torch.tensor(s)
        for j in range(len(s) - 1):
            if m[j + 1]:
                y[i, j] = s[j + 1]
    return x.to(device), y.to(device)


@torch.no_grad()
def evaluate(model, items, device, bs=32, n=512):
    model.eval()
    items = items[:n]
    tot, cnt = 0.0, 0
    for i in range(0, len(items), bs):
        x, y = batch(items[i:i + bs], device)
        logits = model(x)
        loss = F.cross_entropy(logits.view(-1, logits.size(-1)), y.view(-1), ignore_index=-100, reduction="sum")
        tot += loss.item()
        cnt += (y != -100).sum().item()
    model.train()
    return tot / max(1, cnt)


def cmd_train(a):
    torch.manual_seed(a.seed)
    random.seed(a.seed)
    device = "cuda" if torch.cuda.is_available() else "cpu"
    tok = Tokenizer.load(a.tok)
    train, cut = load_split(tok, os.path.join(a.data, "train.jsonl"), a.ctx)
    tests = {s: load_split(tok, os.path.join(a.data, f"{s}.jsonl"), a.ctx)[0] for s in ("val_entity", "test_entity", "test_template")}
    best_path = os.path.join(os.path.dirname(os.path.abspath(a.ckpt)), "best.pt")
    best = float("inf")
    print(f"{len(train)} training sequences ({cut} longer than {a.ctx} dropped), device {device}")
    c = Config(vocab=len(tok.vocab), ctx=a.ctx, d=a.d, layers=a.layers, heads=a.heads, dropout=a.dropout)
    model = Tutor(c).to(device)
    print(f"MOBSEC-SLM: {sum(p.numel() for p in model.parameters()) / 1e6:.2f}M parameters ({c})")
    opt = torch.optim.AdamW(model.parameters(), lr=a.lr, betas=(0.9, 0.95), weight_decay=0.1)
    step = 0
    if os.path.exists(a.ckpt):
        st = torch.load(a.ckpt, map_location=device)
        model.load_state_dict(st["model"])
        opt.load_state_dict(st["opt"])
        step = st["step"]
        best = st.get("best", best)
        print(f"resumed at step {step}")
    use_amp = device == "cuda"
    scaler = torch.amp.GradScaler(enabled=use_amp)
    log = open(a.log, "a", encoding="utf-8")
    t0 = time.time()
    while step < a.steps:
        lr = a.lr * min(1.0, (step + 1) / a.warmup) * (0.1 + 0.9 * 0.5 * (1 + math.cos(math.pi * step / a.steps)))
        for g in opt.param_groups:
            g["lr"] = lr
        x, y = batch(random.sample(train, a.batch), device)
        with torch.autocast(device_type=device, dtype=torch.float16, enabled=use_amp):
            logits = model(x)
            loss = F.cross_entropy(logits.view(-1, logits.size(-1)).float(), y.view(-1), ignore_index=-100)
        opt.zero_grad(set_to_none=True)
        scaler.scale(loss).backward()
        scaler.unscale_(opt)
        torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
        scaler.step(opt)
        scaler.update()
        step += 1
        if step % a.every == 0 or step == a.steps:
            ev = {k: round(evaluate(model, v, device), 4) for k, v in tests.items()}
            line = {"step": step, "loss": round(loss.item(), 4), "lr": lr, "eval_loss": ev, "secs": round(time.time() - t0)}
            print(json.dumps(line), flush=True)
            log.write(json.dumps(line) + "\n")
            log.flush()
            # The checkpoint kept for export is the best on val_entity (entities never trained on,
            # and not the test ones), so the test splits never influence training.
            if ev["val_entity"] < best:
                best = ev["val_entity"]
                torch.save({"config": c.__dict__, "model": model.state_dict(), "step": step, "val_entity": best}, best_path)
                print(f"  new best val_entity {best} → {best_path}", flush=True)
            torch.save({"config": c.__dict__, "model": model.state_dict(), "opt": opt.state_dict(), "step": step, "best": best}, a.ckpt)


def cmd_export(a):
    """int8 weights in the .mbai format read by core/slm-runtime (one f32 scale per row)."""
    st = torch.load(a.ckpt, map_location="cpu")
    c = Config(**st["config"])
    w = st["model"]
    buf = bytearray(b"MBAI" + struct.pack("<6I", 1, c.vocab, c.ctx, c.d, c.layers, c.heads))

    def mat(t):
        t = t.float()
        scale = t.abs().amax(dim=1).clamp(min=1e-8) / 127
        q = torch.round(t / scale[:, None]).clamp(-127, 127).to(torch.int8)
        buf.extend(scale.numpy().astype("<f4").tobytes())
        buf.extend(q.numpy().tobytes())

    def vec(t):
        buf.extend(t.float().numpy().astype("<f4").tobytes())

    mat(w["tok.weight"])
    mat(w["pos.weight"])
    for i in range(c.layers):
        p = f"blocks.{i}."
        vec(w[p + "ln1.weight"]); vec(w[p + "ln1.bias"])
        mat(w[p + "qkv.weight"]); vec(w[p + "qkv.bias"])
        mat(w[p + "proj.weight"]); vec(w[p + "proj.bias"])
        vec(w[p + "ln2.weight"]); vec(w[p + "ln2.bias"])
        mat(w[p + "fc.weight"]); vec(w[p + "fc.bias"])
        mat(w[p + "out.weight"]); vec(w[p + "out.bias"])
    vec(w["ln.weight"]); vec(w["ln.bias"])
    tok = Tokenizer.load(a.tok)
    buf.extend(struct.pack("<I", len(tok.vocab)))
    for t in tok.vocab:
        b = t.encode("utf-8")
        buf.extend(struct.pack("<I", len(b)) + b)
    buf.extend(struct.pack("<I", len(tok.merges)))
    for x, y in tok.merges:
        buf.extend(struct.pack("<II", tok.id[x], tok.id[y]))
    open(a.out, "wb").write(buf)
    print(f"{a.out}: {len(buf) / 1e6:.2f} MB")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["tokenizer", "train", "export"])
    ap.add_argument("--data", default="data")
    ap.add_argument("--tok", default="tokenizer.json")
    ap.add_argument("--vocab", type=int, default=4096)
    ap.add_argument("--steps", type=int, default=8000)
    ap.add_argument("--dropout", type=float, default=0.1)
    ap.add_argument("--batch", type=int, default=64)
    ap.add_argument("--lr", type=float, default=6e-4)
    ap.add_argument("--warmup", type=int, default=500)
    ap.add_argument("--ctx", type=int, default=384)
    ap.add_argument("--d", type=int, default=256)
    ap.add_argument("--layers", type=int, default=8)
    ap.add_argument("--heads", type=int, default=8)
    ap.add_argument("--every", type=int, default=500)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--ckpt", default="ckpt.pt")
    ap.add_argument("--log", default="train_log.jsonl")
    ap.add_argument("--out", default="mobsec-slm.mbai")
    a = ap.parse_args()
    {"tokenizer": cmd_tokenizer, "train": cmd_train, "export": cmd_export}[a.cmd](a)
