"""Helpers shared by the export scripts: model folders, golden vectors and the
CLIP BPE tokenizer.json writer.

A model folder produced here is self-describing:
    model.json      spec read by the core (see docs/models.md)
    *.onnx          graphs
    tokenizer.*     tokenizer file referenced by model.json
    golden.json     reference token ids and embeddings computed in Python
    golden_*.rgb    raw RGB test images used by golden.json

`emai_cli validate-model <folder>` (or "Validate" in the app) recomputes the
golden embeddings with the C++ runtime and reports the cosine similarity.
"""

from __future__ import annotations

import gzip
import html
import json
from pathlib import Path
from typing import Iterable, Sequence

import numpy as np

GOLDEN_TEXTS = [
    "a person riding a bicycle",
    "a red car driving at night",
    "people cheering in a stadium",
    "A DOG on the beach!",
]


def write_json(path: Path, value) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def golden_images(size: int, count: int = 2) -> list[np.ndarray]:
    """Deterministic synthetic RGB images (gradients + blocks) of size x size."""
    images = []
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / max(1, size - 1)
    for i in range(count):
        r = (x * 255) if i % 2 == 0 else (1 - y) * 255
        g = (y * 200 + 30 * i) % 255
        b = ((x + y) * 127 + 60 * i) % 255
        img = np.stack([r, g, b], axis=-1).astype(np.uint8)
        img[size // 4: size // 2, size // 4: size // 2] = [240, 30, 30]
        images.append(img)
    return images


def write_golden(out: Path, texts: Sequence[str], text_ids: Sequence[Sequence[int]] | None,
                 text_embeddings: np.ndarray, images: Sequence[np.ndarray], image_embeddings: np.ndarray) -> None:
    entries = []
    for i, t in enumerate(texts):
        e = {"text": t, "embedding": _normalize(text_embeddings[i]).tolist()}
        if text_ids is not None:
            e["ids"] = [int(v) for v in text_ids[i]]
        entries.append(e)
    image_entries = []
    for i, img in enumerate(images):
        name = f"golden_{i}.rgb"
        (out / name).write_bytes(np.ascontiguousarray(img, dtype=np.uint8).tobytes())
        image_entries.append({"file": name, "width": int(img.shape[1]), "height": int(img.shape[0]),
                              "embedding": _normalize(image_embeddings[i]).tolist()})
    write_json(out / "golden.json", {"texts": entries, "images": image_entries})


def _normalize(v: np.ndarray) -> np.ndarray:
    v = np.asarray(v, dtype=np.float32).reshape(-1)
    n = float(np.linalg.norm(v))
    return v / n if n > 0 else v


# --------------------------------------------------------------------------- CLIP BPE
def bytes_to_unicode() -> dict[int, str]:
    bs = list(range(ord("!"), ord("~") + 1)) + list(range(ord("¡"), ord("¬") + 1)) + list(range(ord("®"), ord("ÿ") + 1))
    cs = bs[:]
    n = 0
    for b in range(256):
        if b not in bs:
            bs.append(b)
            cs.append(256 + n)
            n += 1
    return dict(zip(bs, [chr(c) for c in cs]))


def clip_tokenizer_json(bpe_vocab_gz: Path) -> dict:
    """Build a Hugging Face style tokenizer.json (BPE vocab + merges) from
    OpenAI/open_clip's bpe_simple_vocab_16e6.txt.gz, with the exact id layout
    of open_clip's SimpleTokenizer."""
    merges_raw = gzip.open(bpe_vocab_gz).read().decode("utf-8").split("\n")
    merges = [tuple(m.split()) for m in merges_raw[1:49152 - 256 - 2 + 1]]
    vocab = list(bytes_to_unicode().values())
    vocab = vocab + [v + "</w>" for v in vocab]
    for m in merges:
        vocab.append("".join(m))
    vocab.extend(["<|startoftext|>", "<|endoftext|>"])
    return {
        "version": "1.0",
        "added_tokens": [],
        "model": {
            "type": "BPE",
            "end_of_word_suffix": "</w>",
            "vocab": {tok: i for i, tok in enumerate(vocab)},
            "merges": [" ".join(m) for m in merges],
        },
    }


def whitespace_clean(text: str) -> str:
    import re
    return re.sub(r"\s+", " ", text).strip()


def basic_clean(text: str) -> str:
    try:
        import ftfy
        text = ftfy.fix_text(text)
    except ImportError:  # pragma: no cover
        pass
    return html.unescape(html.unescape(text)).strip()


def pad(ids: Iterable[int], length: int, pad_id: int = 0) -> list[int]:
    ids = list(ids)[:length]
    return ids + [pad_id] * (length - len(ids))
