# Models

Every model is a **folder** with a `model.json` manifest and its files. The
core never hard-codes a model: the manifest names the backend and gives all of
its parameters.

| Role | Purpose | Backends |
|---|---|---|
| `frame_encoder` (required) | image and text embeddings | `onnx_clip` |
| `verifier` (optional) | checks candidates in Accurate mode, writes captions | `llama_mtmd`, `none` |
| `shot_detector` | cut detection | `histogram` (built-in), `transnetv2_onnx` |

## Catalog

The catalog is `config/models.catalog.json`, which is bundled in the app. Each
entry is a manifest plus install information:

```json
{
  "id": "qwen3-vl-4b-instruct-q4_k_m",
  "name": "Qwen3-VL 4B Instruct · Q4_K_M",
  "role": "verifier",
  "backend": "llama_mtmd",
  "license": { "name": "Apache-2.0", "status": "ok" },
  "hardware": "GPU with 6-8 GB recommended",
  "size_bytes": 3400000000,
  "recommended": true,
  "source": {
    "type": "download",
    "files": [{ "path": "model.gguf", "url": "https://…", "sha256": "optional" }]
  },
  "params": { "model": "model.gguf", "mmproj": "mmproj.gguf", "n_ctx": 8192 }
}
```

`source.type` is one of three values:

- `download`: the app fetches the files (with resume and optional SHA-256).
- `export`: build the folder locally with `tools/export`.
- `builtin`: nothing to download.

Users can add entries in `<data>/models/catalog.user.json`, which uses the same
schema, or register any folder with **Models → Add from folder**.

> The download URLs point at Hugging Face repositories. They were not checked
> from the build environment, so if a repository renames a file, fix the URL
> in the catalog. No code change is needed.

## Included entries

| Model | Role | Size | License | Notes |
|---|---|---|---|---|
| SigLIP 2 Base/16 224 | encoder | 1.5 GB | Apache-2.0 | default, multilingual |
| SigLIP 2 Large/16 256 | encoder | 3.5 GB | Apache-2.0 | more accurate, slower; GPU or Apple Silicon |
| Perception Encoder Core S/16 384 | encoder | 0.3 GB | Apache-2.0 | strong on actions; export |
| MobileCLIP 2 S2 | encoder | 0.4 GB | Apple AMLR (review) | fastest on CPU; export |
| Qwen3-VL 4B Instruct Q4_K_M | verifier | 3.4 GB | Apache-2.0 | default on 8 GB GPUs |
| Qwen3-VL 2B Instruct Q4_K_M | verifier | 1.55 GB | Apache-2.0 | laptops / CPU, phones with 4 GB+ |
| Qwen3.5 0.8B Q4_K_M | verifier | 0.74 GB | Apache-2.0 | lightest and about twice as fast; shorter descriptions, safety from the encoder |
| Whisper large-v3 turbo Q5_0 | transcriber | 0.57 GB | MIT | default with a GPU / Apple Silicon |
| Whisper small | transcriber | 0.49 GB | MIT | CPUs |
| Whisper base | transcriber | 0.15 GB | MIT | fastest |
| Histogram | shots | — | built-in | default |
| TransNetV2 | shots | 30 MB | MIT | better on fades; export |

## `onnx_clip` parameters

```json
{
  "image_model": "image_encoder.onnx",
  "text_model": "text_encoder.onnx",
  "embedding_dim": 768,
  "batch_size": 16,
  "image": { "size": 224, "resize": "squash | shortest_center_crop", "mean": [0.5,0.5,0.5], "std": [0.5,0.5,0.5],
             "input": "pixel_values", "output": "image_embeds" },
  "text": { "input": "input_ids", "output": "text_embeds", "attention_mask_input": "", "context_length": 64, "lowercase": true },
  "tokenizer": { "type": "sentencepiece | clip_bpe", "file": "tokenizer.model", "add_bos": false, "add_eos": true, "pad_id": 0 },
  "calibration": { "type": "sigmoid", "slope": 40, "center": 0.02 },
  "prompt_templates": ["a photo of {}.", "a video frame showing {}."]
}
```

- Image input: `float32 [N,3,S,S]`. Text input: `int64` or `int32` `[N,L]`. Both outputs must be `[N,D]`; they are L2-normalized by the core.
- Input and output names are checked when the model loads, and the error lists the available names.
- Calibration turns cosine similarity into a probability:
  - `sigmoid`: `p = σ(slope · (sim − max(sim_background) − center))`
  - `softmax`: softmax over `[concept, backgrounds…] / temperature`, as CLIP-style models are trained
  - `raw`: the cosine similarity itself

## `llama_mtmd` parameters

`model`, `mmproj` (GGUF files), `n_ctx` (8192), `n_batch` (1024),
`n_gpu_layers` (-1 = all, 0 = CPU), `max_tokens` (256), `temperature` (0),
`image_max_side` (448), `describe_max_tokens` (900, scene descriptions),
`safety` (true; false drops the model's content-safety flags, and the frame
encoder's vocabulary scan reports safety instead — for small models that flag
far too much). Any vision model supported by llama.cpp's libmtmd works:
Qwen3-VL, Qwen3.5, Qwen2.5-VL,
Gemma 3/4, MiniCPM-V, SmolVLM … The same loaded model verifies search results
and writes scene descriptions; both outputs are constrained to JSON by a GBNF
grammar, so small models cannot produce unparsable answers.

The verifier's model is what makes descriptions specific: team names, scores
and on-screen text depend on its OCR and world knowledge. Use the 4B model
(or larger) when that matters.

## `whisper_cpp` parameters

`model` (a ggml Whisper `.bin`), `language` (`auto` or an ISO code),
`beam_size` (1 = greedy), `translate` (to English), `use_gpu`. Any
whisper.cpp-compatible model works, including quantized and distilled ones.

## Export and validate

```sh
pip install -r tools/export/requirements.txt
python tools/export/export_clip.py siglip2-base-p16-224 --out ~/models/siglip2
core/build/emai_cli validate-model ~/models/siglip2
```

`validate-model` compares the C++ tokenizer and embeddings with the Python
reference vectors in `golden.json`. The cosine similarity must be above 0.99.
The same check runs from **Models → Validate** in the app.

## Adding a new model

- **Same kind (another CLIP-like encoder or VLM).** Write its `model.json` (or a catalog entry). That is all.
- **New architecture of a known role.** Add a recipe to `tools/export/export_clip.py` if it can be exported to the `onnx_clip` contract.
- **New runtime** (for example LiteRT-LM or Core ML). Implement the role's interface and register it. See [`extending.md`](extending.md).

## Evaluating

Annotate a set of your own videos:

```json
{ "items": [ { "video": "clips/ride.mp4", "query": "riding a bicycle", "segments": [[12.0, 45.5]] } ] }
```

```sh
emai_cli eval --config engine.json annotations.json            # cascade (with verifier)
emai_cli eval --config engine.json annotations.json --no-verify # embedding only
```

The report contains mIoU, R@1 at IoU 0.3/0.5/0.7, and segment precision, recall
and F1 at IoU 0.5. Use it to compare encoders, verifiers and pipeline settings
(for example SigLIP 2 vs PE-Core, or Qwen3-VL-4B vs Gemma 4), as the design
document recommends.
