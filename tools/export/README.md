# Model export tools

Scripts that turn upstream checkpoints into self-describing model folders the
core can load. They are only needed on a developer machine, not at runtime.

```sh
python -m venv .venv && . .venv/bin/activate
pip install -r tools/export/requirements.txt

python tools/export/export_clip.py siglip2-base-p16-224 --out models/siglip2-base-p16-224
python tools/export/export_clip.py pe-core-s16-384      --out models/pe-core-s16-384
python tools/export/export_clip.py mobileclip2-s2       --out models/mobileclip2-s2
python tools/export/export_transnetv2.py                --out models/transnetv2

core/build/emai_cli validate-model models/siglip2-base-p16-224
```

Each folder gets a `model.json` (spec), the ONNX graphs, the tokenizer and a
`golden.json` with reference token ids and embeddings computed in Python.
`validate-model` (or **Validate** in the app) recomputes them with the C++
runtime; cosine similarity above 0.99 means preprocessing, tokenization and
the graphs agree.

`prepare_models.py <model folder>` writes `text_encoder.fp16.onnx`, a
half-precision copy of the text encoder (half the memory, near-lossless). The
engine uses it only in near-lossless mode (see `docs/configuration.md`).

`test_clip_tokenizer_parity.py` checks the C++ CLIP BPE tokenizer against
open_clip's reference implementation on the real 49k vocabulary (it runs in
CI).

To support another model, add a recipe to `RECIPES` in `export_clip.py` and an
entry to `config/models.catalog.json`; see [`docs/models.md`](../../docs/models.md).
