# MOBSEC-SLM model card

| | |
|---|---|
| Model | MOBSEC-SLM, a decoder-only transformer trained **from random weights** |
| Architecture | MajorBacAI's small GPT (pre-norm, GELU, learned positions, tied embeddings); new configuration and weights |
| Size | 7.47M parameters: d = 256, 8 layers, 8 heads, context 384 tokens, vocabulary 4,096 (own BPE) |
| On device | int8 weights (one scale per row), about 7.6 MB, run by `core/slm-runtime` (Rust, no dependencies) |
| Languages | English and French |
| Training data | `slm/gen_data.py` over `slm/kb/kb.json` (167 documents: 43 tools, 45 commands, 28 errors, 39 concepts, 12 features). Tool facts from Alpine 3.24 aarch64's package index |
| Splits | By entity (about 1 in 7 held out entirely) and by question template (2 of 8 per intent held out) |
| Intended use | MOBSEC's offline coach: explain commands, errors, concepts and features; check tools through app functions; propose installs for the user to confirm |
| Not for | General chat, facts outside the knowledge base, deciding anything on its own |

## How it is used

The model sees the retrieved documents and the app's function results. It answers from
them, or asks for one of six read-only functions (`docs/coach-protocol.md`). The app runs
the function, never the model. Installing needs the user's confirmation.

## Results

Not trained yet. This section is filled from `slm/evaluate.py` (`eval_report.json`) after the
Colab run. No number is written here by hand.

## Limits

- Small and domain-specific: outside the documents it was trained to use, it will be wrong.
- The training data is generated from templates; there is no real user data yet.
