#!/usr/bin/env python3
"""Check that the C++ CLIP BPE tokenizer matches open_clip's SimpleTokenizer.

Usage:
    python tools/export/test_clip_tokenizer_parity.py --emai-cli core/build/emai_cli \
        --open-clip-dir <folder containing open_clip/tokenizer.py and bpe_simple_vocab_16e6.txt.gz>

open_clip does not need to be installed: tokenizer.py is loaded directly (torch is stubbed).
"""

import argparse
import importlib.util
import json
import subprocess
import sys
import tempfile
import types
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from model_package import clip_tokenizer_json, write_json  # noqa: E402

CASES = [
    "a person riding a bicycle",
    "A RED car, driving at night...",
    "people cheering in a stadium!!",
    "it's the dog's toy",
    "Café crème brûlée",
    "2 cats and 3 dogs",
    "   multiple   spaces\tand\nnewlines ",
    "emoji 🚲 bike",
    "the U.S. flag waving",
    "<|endoftext|> special",
]


def load_simple_tokenizer(folder: Path):
    if "torch" not in sys.modules:
        stub = types.ModuleType("torch")
        stub.LongTensor = stub.Tensor = object  # only used in annotations
        sys.modules["torch"] = stub
    spec = importlib.util.spec_from_file_location("oc_tokenizer", folder / "open_clip" / "tokenizer.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.SimpleTokenizer(bpe_path=str(folder / "open_clip" / "bpe_simple_vocab_16e6.txt.gz"))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--emai-cli", required=True)
    ap.add_argument("--open-clip-dir", required=True, type=Path)
    args = ap.parse_args()

    ref = load_simple_tokenizer(args.open_clip_dir)
    with tempfile.TemporaryDirectory() as tmp:
        d = Path(tmp)
        write_json(d / "tokenizer.json", clip_tokenizer_json(args.open_clip_dir / "open_clip" / "bpe_simple_vocab_16e6.txt.gz"))
        write_json(d / "model.json", {
            "id": "clip-tokenizer-test", "role": "frame_encoder", "backend": "onnx_clip",
            "params": {"text": {"context_length": 77, "lowercase": True},
                       "tokenizer": {"type": "clip_bpe", "file": "tokenizer.json"}},
        })
        failures = 0
        for text in CASES:
            expected = [ref.sot_token_id] + ref.encode(text) + [ref.eot_token_id]
            out = subprocess.run([args.emai_cli, "tokenize", str(d), text], capture_output=True, text=True, check=True)
            got = json.loads(out.stdout)
            ok = got == expected[:77]
            failures += 0 if ok else 1
            print(("OK  " if ok else "FAIL"), repr(text), "" if ok else f"\n  expected {expected}\n  got      {got}")
    print(f"{len(CASES) - failures}/{len(CASES)} match")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
