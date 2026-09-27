#!/usr/bin/env python3
"""Export TransNetV2 (Souček & Lokoč, MIT license) to ONNX for the core's
`transnetv2_onnx` shot detector.

    python tools/export/export_transnetv2.py --out models/transnetv2

Steps: clone github.com/soCzech/TransNetV2, load the PyTorch port with the
converted weights and export a graph that takes float32 frames
[1, 100, 27, 48, 3] (RGB, 0..255) and returns per-frame transition
probabilities [1, 100, 1].

The PyTorch weights are produced by the repository's
inference-pytorch/convert_weights.py (needs TensorFlow once); pass them with
--weights if you already have transnetv2-pytorch-weights.pth.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = "https://github.com/soCzech/TransNetV2.git"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--weights", type=Path, help="transnetv2-pytorch-weights.pth (converted from the TF weights)")
    ap.add_argument("--repo", type=Path, help="existing TransNetV2 checkout")
    args = ap.parse_args()

    import torch

    repo = args.repo
    tmp = None
    if repo is None:
        tmp = tempfile.TemporaryDirectory()
        repo = Path(tmp.name) / "TransNetV2"
        subprocess.run(["git", "clone", "--depth", "1", REPO, str(repo)], check=True)
    sys.path.insert(0, str(repo / "inference-pytorch"))
    from transnetv2_pytorch import TransNetV2  # type: ignore

    weights = args.weights
    if weights is None:
        weights = repo / "inference-pytorch" / "transnetv2-pytorch-weights.pth"
        if not weights.exists():
            subprocess.run([sys.executable, "convert_weights.py"], cwd=repo / "inference-pytorch", check=True)
    net = TransNetV2()
    net.load_state_dict(torch.load(weights, map_location="cpu"))
    net.eval()

    class Wrapper(torch.nn.Module):
        def __init__(self, n):
            super().__init__()
            self.n = n

        def forward(self, frames):
            out = self.n(frames.to(torch.uint8))
            logits = out[0] if isinstance(out, tuple) else out
            return torch.sigmoid(logits)

    args.out.mkdir(parents=True, exist_ok=True)
    torch.onnx.export(Wrapper(net), (torch.zeros(1, 100, 27, 48, 3),), str(args.out / "transnetv2.onnx"),
                      input_names=["frames"], output_names=["single_frame_pred"], opset_version=17, dynamo=False)
    spec = {
        "id": "transnetv2",
        "name": "TransNetV2",
        "role": "shot_detector",
        "backend": "transnetv2_onnx",
        "license": {"name": "MIT", "status": "ok"},
        "params": {"model": "transnetv2.onnx", "threshold": 0.5, "min_shot_sec": 0.5,
                   "input": "frames", "output": "single_frame_pred", "fps": 25.0},
    }
    (args.out / "model.json").write_text(json.dumps(spec, indent=2) + "\n")
    print(f"exported TransNetV2 to {args.out}")
    if tmp:
        tmp.cleanup()


if __name__ == "__main__":
    main()
