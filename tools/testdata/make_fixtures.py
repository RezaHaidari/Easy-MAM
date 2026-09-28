#!/usr/bin/env python3
"""Generate small synthetic fixtures for the core's integration tests.

Everything here is fake but structurally identical to real assets, so the
whole pipeline (FFmpeg decode -> ONNX Runtime encoders -> tokenizers ->
scoring -> segmentation -> caching) runs end to end without downloading any
model weights.

Outputs (under --out):
  colors.mp4                30 s video: red 0-10 s, green 10-20 s, blue 20-30 s, 440 Hz tone
  motion60.mp4              6 s, 60 fps, H.264 with B-frames, 4 s GOP, 660 Hz tone (seek/grab/proxy tests)
  eval.json                 annotations for `emai_cli eval`
  models/fake-clip/         model.json, image_encoder.onnx, text_encoder.onnx,
                            tokenizer.json (CLIP BPE), golden.json + golden_0.rgb
  models/fake-transnet/     model.json, transnetv2.onnx (frame-difference detector)
  spm/                      tokenizer.model (SentencePiece) + golden.json

Requirements: numpy, onnx, sentencepiece (optional) and the ffmpeg CLI.
"""

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

import numpy as np

try:
    import onnx
    from onnx import TensorProto, helper, numpy_helper
except ImportError:  # pragma: no cover
    sys.exit("make_fixtures.py needs the 'onnx' package: pip install onnx numpy")

OPSET = 17
IR_VERSION = 8
DIM = 8
CONTEXT = 16
COLOR_DIMS = {"red": 0, "green": 1, "blue": 2}
GENERIC_DIM = 3


# --------------------------------------------------------------------------- video
def make_video(out: Path) -> None:
    if shutil.which("ffmpeg") is None:
        sys.exit("ffmpeg CLI not found; install FFmpeg to generate the test video")
    colors = ["red", "green", "blue"]
    cmd = ["ffmpeg", "-y", "-loglevel", "error"]
    for c in colors:
        cmd += ["-f", "lavfi", "-i", f"color=c={c}:s=320x240:d=10:r=25"]
    cmd += ["-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=30"]
    cmd += [
        "-filter_complex", "".join(f"[{i}:v]" for i in range(len(colors))) + f"concat=n={len(colors)}:v=1:a=0[v]",
        "-map", "[v]", "-map", f"{len(colors)}:a", "-c:a", "aac", "-b:a", "64k", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-g", "50", "-preset", "veryfast",
        str(out / "colors.mp4"),
    ]
    try:
        subprocess.run(cmd, check=True)
    except subprocess.CalledProcessError:
        cmd[cmd.index("libx264")] = "mpeg4"  # ffmpeg builds without x264
        subprocess.run(cmd, check=True)
    (out / "eval.json").write_text(json.dumps({
        "items": [
            {"video": "colors.mp4", "query": "red", "segments": [[0, 10]]},
            {"video": "colors.mp4", "query": "green", "segments": [[10, 20]]},
            {"video": "colors.mp4", "query": "blue", "segments": [[20, 30]]},
        ]
    }, indent=2))


# ------------------------------------------------------------------ CLIP-style BPE
def bytes_to_unicode():
    bs = list(range(ord("!"), ord("~") + 1)) + list(range(0xA1, 0xAC + 1)) + list(range(0xAE, 0xFF + 1))
    cs = bs[:]
    n = 0
    for b in range(256):
        if b not in bs:
            bs.append(b)
            cs.append(256 + n)
            n += 1
    return {b: chr(c) for b, c in zip(bs, cs)}


BYTE_ENCODER = bytes_to_unicode()
WORDS = ["red", "green", "blue", "yellow", "a", "photo", "of", "video", "frame", "showing"]


def build_tokenizer():
    vocab = {}
    for ch in BYTE_ENCODER.values():
        vocab[ch] = len(vocab)
    for ch in list(BYTE_ENCODER.values()):
        vocab[ch + "</w>"] = len(vocab)
    # Learn merges the way BPE training does: every new merge applies on top of
    # the earlier ones, so each word always collapses into a single token.
    merges = []
    for w in WORDS:
        while True:
            syms = bpe(w, {tuple(m.split(" ")): i for i, m in enumerate(merges)})
            if len(syms) == 1:
                break
            a, b = syms[0], syms[1]
            merges.append(f"{a} {b}")
            vocab.setdefault(a + b, len(vocab))
    vocab["<|startoftext|>"] = len(vocab)
    vocab["<|endoftext|>"] = len(vocab)
    return vocab, merges


def bpe(word, ranks):
    syms = list(word[:-1]) + [word[-1] + "</w>"]
    while len(syms) > 1:
        pairs = [(ranks.get((syms[i], syms[i + 1]), 1 << 30), i) for i in range(len(syms) - 1)]
        rank, i = min(pairs)
        if rank == 1 << 30:
            break
        a, b = syms[i], syms[i + 1]
        merged, k = [], 0
        while k < len(syms):
            if k + 1 < len(syms) and syms[k] == a and syms[k + 1] == b:
                merged.append(a + b)
                k += 2
            else:
                merged.append(syms[k])
                k += 1
        syms = merged
    return syms


def tokenize(text, vocab, merges):
    """Reference tokenizer for ASCII text (lowercase words and punctuation runs)."""
    import re
    ranks = {tuple(m.split(" ")): i for i, m in enumerate(merges)}
    ids = [vocab["<|startoftext|>"]]
    for tok in re.findall(r"[a-z]+|[0-9]|[^\sa-z0-9]+", " ".join(text.lower().split())):
        encoded = "".join(BYTE_ENCODER[b] for b in tok.encode("utf-8"))
        ids += [vocab[p] for p in bpe(encoded, ranks) if p in vocab]
    ids.append(vocab["<|endoftext|>"])
    return ids[:CONTEXT - 1] + [vocab["<|endoftext|>"]] if len(ids) > CONTEXT else ids


def text_table(vocab):
    table = np.zeros((len(vocab), DIM), dtype=np.float32)
    for token, idx in vocab.items():
        if token in ("<|startoftext|>", "<|endoftext|>"):
            continue
        word = token[:-4] if token.endswith("</w>") else None
        if word in COLOR_DIMS:
            table[idx, COLOR_DIMS[word]] = 1.0
        else:
            table[idx, GENERIC_DIM] = 1.0
    table[0] = 0.0  # pad id 0 must not contribute
    return table


def save_model(graph, path: Path) -> None:
    model = helper.make_model(graph, opset_imports=[helper.make_opsetid("", OPSET)], producer_name="emai-fixtures")
    model.ir_version = IR_VERSION
    onnx.checker.check_model(model)
    onnx.save(model, str(path))


def make_fake_clip(out: Path) -> None:
    d = out / "models" / "fake-clip"
    d.mkdir(parents=True, exist_ok=True)
    vocab, merges = build_tokenizer()

    # Image encoder: mean RGB (after (x-0.5)/0.5 normalisation) -> [0,1] -> projection.
    w_img = np.zeros((3, DIM), dtype=np.float32)
    w_img[0, 0] = w_img[1, 1] = w_img[2, 2] = 1.0
    image_graph = helper.make_graph(
        [
            helper.make_node("ReduceMean", ["pixel_values"], ["mean"], axes=[2, 3], keepdims=0),
            helper.make_node("Add", ["mean", "one"], ["shifted"]),
            helper.make_node("Mul", ["shifted", "half"], ["rgb"]),
            helper.make_node("MatMul", ["rgb", "w_img"], ["image_embeds"]),
        ],
        "fake_clip_image",
        [helper.make_tensor_value_info("pixel_values", TensorProto.FLOAT, ["batch", 3, 32, 32])],
        [helper.make_tensor_value_info("image_embeds", TensorProto.FLOAT, ["batch", DIM])],
        [
            numpy_helper.from_array(np.array(1.0, dtype=np.float32), "one"),
            numpy_helper.from_array(np.array(0.5, dtype=np.float32), "half"),
            numpy_helper.from_array(w_img, "w_img"),
        ],
    )
    save_model(image_graph, d / "image_encoder.onnx")

    # Text encoder: sum of per-token embeddings.
    table = text_table(vocab)
    text_graph = helper.make_graph(
        [
            helper.make_node("Gather", ["table", "input_ids"], ["tok"]),
            helper.make_node("ReduceSum", ["tok", "axis1"], ["text_embeds"], keepdims=0),
        ],
        "fake_clip_text",
        [helper.make_tensor_value_info("input_ids", TensorProto.INT64, ["batch", CONTEXT])],
        [helper.make_tensor_value_info("text_embeds", TensorProto.FLOAT, ["batch", DIM])],
        [numpy_helper.from_array(table, "table"), numpy_helper.from_array(np.array([1], dtype=np.int64), "axis1")],
    )
    save_model(text_graph, d / "text_encoder.onnx")

    (d / "tokenizer.json").write_text(json.dumps({"model": {"type": "BPE", "vocab": vocab, "merges": merges}}))
    spec = {
        "id": "fake-clip",
        "name": "Fake CLIP (test fixture)",
        "role": "frame_encoder",
        "backend": "onnx_clip",
        "license": {"name": "test", "status": "ok"},
        "params": {
            "image_model": "image_encoder.onnx",
            "text_model": "text_encoder.onnx",
            "embedding_dim": DIM,
            "batch_size": 8,
            "image": {"size": 32, "resize": "squash", "mean": [0.5] * 3, "std": [0.5] * 3,
                      "input": "pixel_values", "output": "image_embeds"},
            "text": {"input": "input_ids", "output": "text_embeds", "context_length": CONTEXT, "lowercase": True},
            "tokenizer": {"type": "clip_bpe", "file": "tokenizer.json", "pad_id": 0},
            "calibration": {"type": "sigmoid", "slope": 10.0, "center": 0.5},
            "prompt_templates": ["{}"],
        },
    }
    (d / "model.json").write_text(json.dumps(spec, indent=2))

    # Golden vectors computed with the Python reference implementation.
    def normalize(v):
        n = np.linalg.norm(v)
        return (v / n if n > 0 else v).astype(np.float32)

    texts = []
    for t in ["red", "a photo of green", "blue video frame"]:
        ids = tokenize(t, vocab, merges)
        texts.append({"text": t, "ids": ids, "embedding": normalize(table[ids].sum(axis=0)).tolist()})
    img = np.zeros((32, 32, 3), dtype=np.uint8)
    img[..., 2] = 255
    (d / "golden_0.rgb").write_bytes(img.tobytes())
    mean = img.reshape(-1, 3).mean(axis=0) / 255.0
    emb = normalize(mean @ w_img)
    golden = {"texts": texts, "images": [{"file": "golden_0.rgb", "width": 32, "height": 32, "embedding": emb.tolist()}]}
    (d / "golden.json").write_text(json.dumps(golden, indent=2))


def make_fake_transnet(out: Path) -> None:
    d = out / "models" / "fake-transnet"
    d.mkdir(parents=True, exist_ok=True)
    # Probability of a transition after frame i = scaled mean |frame[i+1] - frame[i]|.
    const = lambda name, arr: numpy_helper.from_array(np.array(arr, dtype=np.int64), name)
    graph = helper.make_graph(
        [
            helper.make_node("Slice", ["frames", "s1", "e100", "ax1"], ["next"]),
            helper.make_node("Slice", ["frames", "s0", "e99", "ax1"], ["prev"]),
            helper.make_node("Sub", ["next", "prev"], ["diff"]),
            helper.make_node("Abs", ["diff"], ["adiff"]),
            helper.make_node("ReduceMean", ["adiff"], ["score"], axes=[2, 3, 4], keepdims=0),
            helper.make_node("Pad", ["score", "pads"], ["padded"]),
            helper.make_node("Mul", ["padded", "scale"], ["scaled"]),
            helper.make_node("Min", ["scaled", "cap"], ["prob"]),
            helper.make_node("Unsqueeze", ["prob", "ax2"], ["single_frame_pred"]),
        ],
        "fake_transnet",
        [helper.make_tensor_value_info("frames", TensorProto.FLOAT, [1, 100, 27, 48, 3])],
        [helper.make_tensor_value_info("single_frame_pred", TensorProto.FLOAT, [1, 100, 1])],
        [
            const("s1", [1]), const("e100", [100]), const("s0", [0]), const("e99", [99]), const("ax1", [1]),
            const("pads", [0, 0, 0, 1]), const("ax2", [2]),
            numpy_helper.from_array(np.array(4.0 / 255.0, dtype=np.float32), "scale"),
            numpy_helper.from_array(np.array(1.0, dtype=np.float32), "cap"),
        ],
    )
    save_model(graph, d / "transnetv2.onnx")
    spec = {
        "id": "fake-transnet",
        "name": "Fake TransNetV2 (test fixture)",
        "role": "shot_detector",
        "backend": "transnetv2_onnx",
        "params": {"model": "transnetv2.onnx", "threshold": 0.5, "min_shot_sec": 0.5,
                   "input": "frames", "output": "single_frame_pred"},
    }
    (d / "model.json").write_text(json.dumps(spec, indent=2))


def make_spm(out: Path) -> None:
    try:
        import sentencepiece as spm
    except ImportError:
        print("sentencepiece not installed; skipping the SentencePiece fixture")
        return
    d = out / "spm"
    d.mkdir(parents=True, exist_ok=True)
    corpus = d / "corpus.txt"
    corpus.write_text("\n".join([
        "a red car drives down the road", "a green tree in the park", "a person riding a blue bicycle",
        "people watching a football match", "the flag waves in the wind", "a dog runs on the beach",
    ] * 20))
    spm.SentencePieceTrainer.train(input=str(corpus), model_prefix=str(d / "tokenizer"), vocab_size=64,
                                   model_type="bpe", character_coverage=1.0, bos_id=1, eos_id=2, pad_id=0,
                                   unk_id=3, minloglevel=2)
    corpus.unlink()
    (d / "tokenizer.vocab").unlink(missing_ok=True)
    sp = spm.SentencePieceProcessor(model_file=str(d / "tokenizer.model"))
    cases = [{"text": t, "ids": sp.encode(t)} for t in ["a red car", "riding a bicycle in the park", "unknown words!"]]
    (d / "golden.json").write_text(json.dumps({"eos_id": sp.eos_id(), "cases": cases}, indent=2))


def make_motion60(out: Path) -> None:
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc2=s=320x180:r=60:d=6",
        "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=48000:duration=6",
        "-c:v", "libx264", "-preset", "veryfast", "-bf", "3", "-g", "240", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "64k", "-shortest",
        str(out / "motion60.mp4"),
    ]
    try:
        subprocess.run(cmd, check=True)
    except subprocess.CalledProcessError:
        cmd[cmd.index("libx264")] = "mpeg4"
        subprocess.run(cmd, check=True)



# ------------------------------------------------------------------ still images
def write_image(pixels: np.ndarray, path: Path) -> None:
    """RGB array -> PNG/JPEG through the ffmpeg CLI (via a PPM)."""
    h, w, _ = pixels.shape
    ppm = path.with_suffix(".ppm")
    ppm.write_bytes(f"P6 {w} {h} 255\n".encode() + pixels.astype(np.uint8).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(ppm), "-q:v", "2", str(path)], check=True)
    ppm.unlink()


def make_images(out: Path) -> None:
    # shapes.png: white 320x240 with a red square and a green rectangle (boxes known to the tests).
    img = np.full((240, 320, 3), 255, dtype=np.uint8)
    img[40:140, 40:140] = (255, 0, 0)
    img[100:210, 180:290] = (0, 200, 0)
    write_image(img, out / "shapes.png")

    # rotated.jpg: stored as red|blue (64x32) with EXIF orientation 6 (turn 90 degrees clockwise):
    # upright it is 32x64 with red on top.
    img = np.zeros((32, 64, 3), dtype=np.uint8)
    img[:, :32] = (255, 0, 0)
    img[:, 32:] = (0, 0, 255)
    plain = out / "rotated_plain.jpg"
    write_image(img, plain)
    data = plain.read_bytes()
    plain.unlink()
    tiff = b"MM\x00\x2a\x00\x00\x00\x08" + b"\x00\x01" + b"\x01\x12\x00\x03\x00\x00\x00\x01\x00\x06\x00\x00" + b"\x00\x00\x00\x00"
    payload = b"Exif\x00\x00" + tiff
    app1 = b"\xff\xe1" + (len(payload) + 2).to_bytes(2, "big") + payload
    (out / "rotated.jpg").write_bytes(data[:2] + app1 + data[2:])


def make_fake_sam(out: Path) -> None:
    """A SAM 2-shaped segmenter whose mask is exactly the box it is given."""
    d = out / "models" / "fake-sam"
    d.mkdir(parents=True, exist_ok=True)
    f = TensorProto.FLOAT
    enc = helper.make_graph(
        [
            helper.make_node("ReduceMean", ["pixel_values"], ["m"], axes=[1, 2, 3], keepdims=1),
            helper.make_node("Expand", ["m", "s0"], ["image_embeddings.0"]),
            helper.make_node("Expand", ["m", "s1"], ["image_embeddings.1"]),
            helper.make_node("Expand", ["m", "s2"], ["image_embeddings.2"]),
        ],
        "fake_sam_encoder",
        [helper.make_tensor_value_info("pixel_values", f, ["batch", 3, 1024, 1024])],
        [
            helper.make_tensor_value_info("image_embeddings.0", f, ["batch", 32, 256, 256]),
            helper.make_tensor_value_info("image_embeddings.1", f, ["batch", 64, 128, 128]),
            helper.make_tensor_value_info("image_embeddings.2", f, ["batch", 256, 64, 64]),
        ],
        [
            numpy_helper.from_array(np.array([1, 32, 256, 256], dtype=np.int64), "s0"),
            numpy_helper.from_array(np.array([1, 64, 128, 128], dtype=np.int64), "s1"),
            numpy_helper.from_array(np.array([1, 256, 64, 64], dtype=np.int64), "s2"),
        ],
    )
    save_model(enc, d / "vision_encoder.onnx")

    centers = ((np.arange(256, dtype=np.float32) + 0.5) * 4.0)
    nodes = []
    for i, name in enumerate(["x0", "y0", "x1", "y1"]):
        nodes.append(helper.make_node("Slice", ["input_boxes", f"st{i}", f"en{i}", "ax2"], [name + "_s"]))
        nodes.append(helper.make_node("Reshape", [name + "_s", "shape5"], [name]))
    nodes += [
        helper.make_node("GreaterOrEqual", ["gx", "x0"], ["a"]),
        helper.make_node("LessOrEqual", ["gx", "x1"], ["b"]),
        helper.make_node("GreaterOrEqual", ["gy", "y0"], ["c"]),
        helper.make_node("LessOrEqual", ["gy", "y1"], ["e"]),
        helper.make_node("And", ["a", "b"], ["ab"]),
        helper.make_node("And", ["c", "e"], ["ce"]),
        helper.make_node("And", ["ab", "ce"], ["inside"]),
        helper.make_node("Cast", ["inside"], ["inside_f"], to=f),
        helper.make_node("Mul", ["inside_f", "two"], ["twice"]),
        helper.make_node("Sub", ["twice", "one"], ["logit"]),
        helper.make_node("Concat", ["logit", "logit", "logit"], ["pred_masks"], axis=2),
        helper.make_node("ReduceSum", ["input_boxes", "ax2"], ["sum"], keepdims=1),
        helper.make_node("Mul", ["sum", "zero"], ["zeros"]),
        helper.make_node("Add", ["zeros", "ious"], ["iou_scores"]),
        helper.make_node("Add", ["zeros", "five"], ["object_score_logits"]),
    ]
    inits = [
        numpy_helper.from_array(centers.reshape(1, 1, 1, 1, 256), "gx"),
        numpy_helper.from_array(centers.reshape(1, 1, 1, 256, 1), "gy"),
        numpy_helper.from_array(np.array([1, -1, 1, 1, 1], dtype=np.int64), "shape5"),
        numpy_helper.from_array(np.array([2], dtype=np.int64), "ax2"),
        numpy_helper.from_array(np.array(2.0, dtype=np.float32), "two"),
        numpy_helper.from_array(np.array(1.0, dtype=np.float32), "one"),
        numpy_helper.from_array(np.array(0.0, dtype=np.float32), "zero"),
        numpy_helper.from_array(np.array(5.0, dtype=np.float32), "five"),
        numpy_helper.from_array(np.array([0.7, 0.9, 0.8], dtype=np.float32), "ious"),
    ]
    for i in range(4):
        inits.append(numpy_helper.from_array(np.array([i], dtype=np.int64), f"st{i}"))
        inits.append(numpy_helper.from_array(np.array([i + 1], dtype=np.int64), f"en{i}"))
    dec = helper.make_graph(
        nodes,
        "fake_sam_decoder",
        [
            helper.make_tensor_value_info("input_points", f, ["batch", 1, "points", 2]),
            helper.make_tensor_value_info("input_labels", TensorProto.INT64, ["batch", 1, "points"]),
            helper.make_tensor_value_info("input_boxes", f, ["batch", "boxes", 4]),
            helper.make_tensor_value_info("image_embeddings.0", f, ["batch", 32, 256, 256]),
            helper.make_tensor_value_info("image_embeddings.1", f, ["batch", 64, 128, 128]),
            helper.make_tensor_value_info("image_embeddings.2", f, ["batch", 256, 64, 64]),
        ],
        [
            helper.make_tensor_value_info("iou_scores", f, ["batch", "boxes", 3]),
            helper.make_tensor_value_info("pred_masks", f, ["batch", "boxes", 3, 256, 256]),
            helper.make_tensor_value_info("object_score_logits", f, ["batch", "boxes", 1]),
        ],
        inits,
    )
    save_model(dec, d / "prompt_encoder_mask_decoder.onnx")
    (d / "model.json").write_text(json.dumps({
        "id": "fake-sam",
        "name": "Fake SAM (test fixture)",
        "role": "segmenter",
        "backend": "onnx_sam2",
        "license": {"name": "test", "status": "ok"},
        "params": {"encoder_model": "vision_encoder.onnx", "decoder_model": "prompt_encoder_mask_decoder.onnx",
                   "image_size": 1024},
    }, indent=2))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    make_video(args.out)
    make_motion60(args.out)
    make_fake_clip(args.out)
    make_fake_transnet(args.out)
    make_images(args.out)
    make_fake_sam(args.out)
    make_spm(args.out)
    print(f"fixtures written to {args.out}")


if __name__ == "__main__":
    main()
