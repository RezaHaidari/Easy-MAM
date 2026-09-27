#!/usr/bin/env python3
"""Export a CLIP-style image/text encoder to an Easy MAM AI model folder.

    python tools/export/export_clip.py siglip2-base-p16-224 --out models/siglip2-base-p16-224
    python tools/export/export_clip.py pe-core-s16-384      --out models/pe-core-s16-384
    python tools/export/export_clip.py mobileclip2-s2       --out models/mobileclip2-s2

The folder contains image_encoder.onnx, text_encoder.onnx, the tokenizer,
model.json and golden.json. Add it in the app with Models > "Add from folder",
then press "Validate" to confirm the C++ runtime reproduces the Python
embeddings. Requirements: pip install -r tools/export/requirements.txt

New models: add an entry to RECIPES. Two loaders exist: "hf_siglip" (Hugging
Face transformers SigLIP/SigLIP 2) and "open_clip" (any open_clip model,
including Perception Encoder and MobileCLIP).
"""

from __future__ import annotations

import argparse
import copy
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from model_package import (  # noqa: E402
    GOLDEN_TEXTS,
    clip_tokenizer_json,
    golden_images,
    write_golden,
    write_json,
)

CATALOG = Path(__file__).resolve().parents[2] / "config" / "models.catalog.json"

RECIPES = {
    "siglip2-base-p16-224": {"loader": "hf_siglip", "hf_id": "google/siglip2-base-patch16-224"},
    "siglip2-large-p16-256": {"loader": "hf_siglip", "hf_id": "google/siglip2-large-patch16-256"},
    "pe-core-s16-384": {"loader": "open_clip", "model": "hf-hub:timm/PE-Core-S-16-384"},
    "mobileclip2-s2": {"loader": "open_clip", "model": "MobileCLIP2-S2", "pretrained": "dfndr2b", "reparameterize": True},
}

OPSET = 17


def catalog_entry(model_id: str) -> dict:
    for m in json.loads(CATALOG.read_text())["models"]:
        if m["id"] == model_id:
            return m
    raise SystemExit(f"{model_id} is not in {CATALOG}")


def export_onnx(module, example, path: Path, input_name: str, output_name: str) -> None:
    import torch

    module.eval()
    torch.onnx.export(
        module,
        (example,),
        str(path),
        input_names=[input_name],
        output_names=[output_name],
        dynamic_axes={input_name: {0: "batch"}, output_name: {0: "batch"}},
        opset_version=OPSET,
        do_constant_folding=True,
        dynamo=False,
    )


# --------------------------------------------------------------------------- SigLIP 2 (transformers)
def export_hf_siglip(recipe: dict, spec: dict, out: Path) -> None:
    import torch
    from huggingface_hub import hf_hub_download
    from transformers import AutoModel, AutoProcessor

    model = AutoModel.from_pretrained(recipe["hf_id"], torch_dtype=torch.float32).eval()
    processor = AutoProcessor.from_pretrained(recipe["hf_id"])
    params = spec["params"]
    size = params["image"]["size"]
    ctx = params["text"]["context_length"]

    class Image(torch.nn.Module):
        def __init__(self, m):
            super().__init__()
            self.m = m

        def forward(self, pixel_values):
            return self.m.get_image_features(pixel_values=pixel_values)

    class Text(torch.nn.Module):
        def __init__(self, m):
            super().__init__()
            self.m = m

        def forward(self, input_ids):
            return self.m.get_text_features(input_ids=input_ids)

    export_onnx(Image(model), torch.zeros(1, 3, size, size), out / "image_encoder.onnx", "pixel_values", "image_embeds")
    export_onnx(Text(model), torch.zeros(1, ctx, dtype=torch.long), out / "text_encoder.onnx", "input_ids", "text_embeds")
    tok_file = hf_hub_download(recipe["hf_id"], "tokenizer.model")
    (out / "tokenizer.model").write_bytes(Path(tok_file).read_bytes())

    # Detect special-token behaviour from the reference tokenizer.
    tok = processor.tokenizer
    probe = tok("a photo").input_ids
    params["tokenizer"].update({
        "type": "sentencepiece",
        "file": "tokenizer.model",
        "add_bos": bool(tok.bos_token_id is not None and probe[:1] == [tok.bos_token_id]),
        "add_eos": bool(tok.eos_token_id is not None and probe[-1:] == [tok.eos_token_id]),
        "pad_id": int(tok.pad_token_id or 0),
    })
    params["image"].update({"input": "pixel_values", "output": "image_embeds"})
    params["text"].update({"input": "input_ids", "output": "text_embeds"})
    # Calibration keeps the catalog's sigmoid values (tune with `emai_cli eval`).

    texts = [t.lower() if params["text"].get("lowercase", True) else t for t in GOLDEN_TEXTS]
    inputs = processor(text=texts, padding="max_length", max_length=ctx, truncation=True, return_tensors="pt")
    images = golden_images(size)
    pix = processor(images=images, return_tensors="pt")["pixel_values"]
    with torch.no_grad():
        t_emb = model.get_text_features(input_ids=inputs["input_ids"]).numpy()
        i_emb = model.get_image_features(pixel_values=pix).numpy()
    ids = [[int(v) for v in row if int(v) != params["tokenizer"]["pad_id"]] for row in inputs["input_ids"]]
    write_golden(out, GOLDEN_TEXTS, ids, t_emb, images, i_emb)


# --------------------------------------------------------------------------- open_clip (PE, MobileCLIP)
def export_open_clip(recipe: dict, spec: dict, out: Path) -> None:
    import open_clip
    import torch

    model, _, preprocess = open_clip.create_model_and_transforms(recipe["model"], pretrained=recipe.get("pretrained"))
    model.eval()
    if recipe.get("reparameterize"):
        try:
            from mobileclip.modules.common.mobileone import reparameterize_model
        except ImportError:
            try:
                from timm.utils.model import reparameterize_model
            except ImportError as e:
                raise SystemExit("MobileCLIP export needs `pip install git+https://github.com/apple/ml-mobileclip` or timm>=1.0") from e
        model = reparameterize_model(model)
    tokenizer = open_clip.get_tokenizer(recipe["model"])
    params = spec["params"]
    size = params["image"]["size"]
    ctx = int(getattr(tokenizer, "context_length", params["text"]["context_length"]))
    params["text"]["context_length"] = ctx

    class Image(torch.nn.Module):
        def __init__(self, m):
            super().__init__()
            self.m = m

        def forward(self, pixel_values):
            return self.m.encode_image(pixel_values)

    class Text(torch.nn.Module):
        def __init__(self, m):
            super().__init__()
            self.m = m

        def forward(self, input_ids):
            return self.m.encode_text(input_ids)

    export_onnx(Image(model), torch.zeros(1, 3, size, size), out / "image_encoder.onnx", "pixel_values", "image_embeds")
    export_onnx(Text(model), torch.zeros(1, ctx, dtype=torch.long), out / "text_encoder.onnx", "input_ids", "text_embeds")

    import open_clip.tokenizer as oct
    bpe = Path(oct.default_bpe())
    write_json(out / "tokenizer.json", clip_tokenizer_json(bpe))
    params["tokenizer"].update({"type": "clip_bpe", "file": "tokenizer.json", "pad_id": 0})
    params["image"].update({"input": "pixel_values", "output": "image_embeds"})
    params["text"].update({"input": "input_ids", "output": "text_embeds"})

    # Preprocessing constants from the model's own transform.
    norm = [t for t in getattr(preprocess, "transforms", []) if t.__class__.__name__ == "Normalize"]
    if norm:
        params["image"]["mean"] = [float(v) for v in norm[0].mean]
        params["image"]["std"] = [float(v) for v in norm[0].std]
    scale = float(model.logit_scale.exp().item()) if hasattr(model, "logit_scale") else 100.0
    params["calibration"] = {"type": "softmax", "temperature": round(1.0 / scale, 5)}

    from PIL import Image as PILImage
    images = golden_images(size)
    pix = torch.stack([preprocess(PILImage.fromarray(im)) for im in images])
    texts = GOLDEN_TEXTS
    tokens = tokenizer(texts)
    with torch.no_grad():
        t_emb = model.encode_text(tokens).numpy()
        i_emb = model.encode_image(pix).numpy()
    ids = [[int(v) for v in row if int(v) != 0] for row in tokens]
    write_golden(out, texts, ids, t_emb, images, i_emb)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("model", choices=sorted(RECIPES))
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args()

    recipe = RECIPES[args.model]
    spec = copy.deepcopy(catalog_entry(args.model))
    spec.pop("source", None)
    args.out.mkdir(parents=True, exist_ok=True)
    {"hf_siglip": export_hf_siglip, "open_clip": export_open_clip}[recipe["loader"]](recipe, spec, args.out)
    emb = json.loads((args.out / "golden.json").read_text())["texts"][0]["embedding"]
    spec["params"].update({"image_model": "image_encoder.onnx", "text_model": "text_encoder.onnx", "embedding_dim": len(emb)})
    write_json(args.out / "model.json", spec)
    print(f"exported {args.model} to {args.out} (dim {len(emb)}); validate with: emai_cli validate-model {args.out}")


if __name__ == "__main__":
    np.set_printoptions(precision=4)
    main()
