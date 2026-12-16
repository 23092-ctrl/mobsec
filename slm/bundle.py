#!/usr/bin/env python3
"""Packs what Colab needs (scripts, tokenizer, data) into mobsec-slm-bundle.zip."""
import os
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = ["train.py", "model.py", "tokenizer.py", "evaluate.py", "tokenizer.json"]
with zipfile.ZipFile(os.path.join(HERE, "mobsec-slm-bundle.zip"), "w", zipfile.ZIP_DEFLATED) as z:
    for f in FILES:
        z.write(os.path.join(HERE, f), f)
    for f in sorted(os.listdir(os.path.join(HERE, "data"))):
        z.write(os.path.join(HERE, "data", f), f"data/{f}")
print("mobsec-slm-bundle.zip:", round(os.path.getsize(os.path.join(HERE, "mobsec-slm-bundle.zip")) / 1e6, 1), "MB")
