#!/usr/bin/env python3
"""Write a half-precision copy of a CLIP-style model's text encoder.

`text_encoder.fp16.onnx` is written next to the text encoder: weights in half
precision, inputs and outputs unchanged (float32). Half the memory (SigLIP 2
Base: 1.1 GB -> 0.56 GB). Near-lossless (embeddings differ by ~1e-3 cosine); the
engine only uses it in near-lossless mode, never with "Exact results" on.

Usage:
    pip install onnx onnxconverter-common
    python tools/export/prepare_models.py <model folder>

Then run Validate on the Models page. Text embeddings cached for the fp32 file
are kept apart (the cache key includes the file), so nothing mixes.
"""

from __future__ import annotations

import argparse
import json
import re
import os
import sys
import tempfile
import warnings
from pathlib import Path

import onnx

TWO_GB = 2 * 1024**3


def load(path: Path) -> onnx.ModelProto:
    return onnx.load(str(path), load_external_data=True)


def save(model: onnx.ModelProto, path: Path) -> None:
    """Atomic save; large models keep their weights in a side file."""
    tmp = Path(tempfile.mkstemp(dir=path.parent, prefix=path.name, suffix=".tmp")[1])
    external = model.ByteSize() > TWO_GB
    onnx.save_model(
        model,
        str(tmp),
        save_as_external_data=external,
        all_tensors_to_one_file=True,
        location=path.name + ".data" if external else None,
    )
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def verify(path: Path) -> None:
    """The copy must load: with ONNX Runtime when installed, else with the full ONNX checker."""
    try:
        import onnxruntime as ort
    except ImportError:
        onnx.checker.check_model(str(path), full_check=True)
        return
    ort.InferenceSession(str(path), providers=["CPUExecutionProvider"])


def float32_outputs(model: onnx.ModelProto) -> None:
    """Graph outputs stay float32 (the converter misses some when nodes are blocked)."""
    FLOAT, HALF = onnx.TensorProto.FLOAT, onnx.TensorProto.FLOAT16
    for out in model.graph.output:
        if out.type.tensor_type.elem_type != HALF:
            continue
        half_name = out.name + "_fp16"
        for node in model.graph.node:
            node.output[:] = [half_name if o == out.name else o for o in node.output]
            node.input[:] = [half_name if i == out.name else i for i in node.input]
        model.graph.node.append(onnx.helper.make_node("Cast", [half_name], [out.name], to=FLOAT, name=out.name + "_cast"))
        out.type.tensor_type.elem_type = FLOAT


def fp16_copy(src: Path, dst: Path, attempts: int = 8) -> list[str]:
    """Converts `src`; nodes ONNX Runtime cannot type in half precision stay in float32
    (the converter wraps them in casts). Returns those nodes."""
    from onnxconverter_common import float16

    blocked: list[str] = []
    for _ in range(attempts):
        model = load(src)
        # Type annotations of intermediate values are float32; left in place they contradict
        # the converted graph, so they are inferred anew.
        del model.graph.value_info[:]
        half = float16.convert_float_to_float16(
            model,
            keep_io_types=True,
            node_block_list=blocked,
            disable_shape_infer=model.ByteSize() > TWO_GB,
        )
        del half.graph.value_info[:]
        float32_outputs(half)
        save(half, dst)
        try:
            verify(dst)
            return blocked
        except Exception as e:  # noqa: BLE001 - ORT raises its own exception types
            node = re.search(r"in node \(([^)]+)\)", str(e))
            dst.unlink(missing_ok=True)
            if not node or node.group(1) in blocked:
                raise
            blocked.append(node.group(1))
            print(f"keeping {node.group(1)} in float32")
    raise RuntimeError("could not convert the text encoder to float16")


def main() -> int:
    # Weights below half precision's range are rounded to it; one warning per weight is noise.
    warnings.filterwarnings("ignore", message="the float32 number")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder", type=Path, help="installed model folder (with model.json)")
    args = ap.parse_args()

    spec = json.loads((args.folder / "model.json").read_text())
    text = args.folder / spec.get("params", {}).get("text_model", "text_encoder.onnx")
    dst = args.folder / "text_encoder.fp16.onnx"
    fp16_copy(text, dst)
    print(f"{dst.name}: {dst.stat().st_size / 1e6:.0f} MB (was {text.stat().st_size / 1e6:.0f} MB), loads correctly")
    return 0


if __name__ == "__main__":
    sys.exit(main())
