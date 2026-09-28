// The single place where compiled-in backends are registered.
// To add a backend: implement the interface, then add one line below.

#include "decode/ffmpeg_frame_source.h"
#include "embed/onnx_clip_model.h"
#include "registry/registry.h"
#include "segment/sam2_segmenter.h"
#include "shots/histogram_shot_detector.h"
#include "shots/transnetv2_shot_detector.h"
#include "tokenize/clip_bpe_tokenizer.h"
#if EMAI_WITH_SENTENCEPIECE
#include "tokenize/sentencepiece_tokenizer.h"
#endif
#if EMAI_WITH_LLAMA
#include "verify/llama_mtmd_verifier.h"
#endif
#if EMAI_WITH_WHISPER
#include "transcribe/whisper_transcriber.h"
#endif

namespace emai {

void register_builtin_backends(BackendRegistry& r) {
    // Decoders
    r.add_frame_source("ffmpeg", "FFmpeg (libavformat/libavcodec) with optional hardware decoding",
                       [](const IndexingOptions& o) { return std::make_unique<FfmpegFrameSource>(o.hwaccel); });

    // Shot detectors
    r.add_shot_detector("histogram", "Colour-histogram cut detector (built-in)",
                        [](const ModelSpec& s, const RuntimeOptions&) {
                            return std::make_unique<HistogramShotDetector>(HistogramShotDetector::Options::from_json(s.params));
                        });
    r.add_shot_detector("transnetv2_onnx", "TransNetV2 neural shot detector (ONNX Runtime)",
                        [](const ModelSpec& s, const RuntimeOptions& rt) {
                            return std::make_unique<TransNetV2ShotDetector>(s, rt);
                        });

    // Frame encoders
    r.add_embedding_model("onnx_clip", "CLIP-style dual encoder on ONNX Runtime (SigLIP2, PE, MobileCLIP ...)",
                          [](const ModelSpec& s, const RuntimeOptions& rt, const BackendRegistry& reg) {
                              return std::make_shared<OnnxClipModel>(s, rt, reg);
                          });

    // Tokenizers
    r.add_tokenizer("clip_bpe", "CLIP byte-level BPE (tokenizer.json)", [](const Json& p, const ModelSpec& s) {
        return std::make_unique<ClipBpeTokenizer>(ClipBpeTokenizer::from_params(p, s));
    });
#if EMAI_WITH_SENTENCEPIECE
    r.add_tokenizer("sentencepiece", "SentencePiece model (tokenizer.model)", [](const Json& p, const ModelSpec& s) {
        return std::make_unique<SentencePieceTokenizer>(p, s);
    });
#endif

    // Verifiers
    r.add_verifier("none", "No verification (Fast mode)",
                   [](const ModelSpec&, const RuntimeOptions&) { return std::shared_ptr<IVerifier>(); });
#if EMAI_WITH_LLAMA
    r.add_verifier("llama_mtmd", "Vision-language model on llama.cpp (Qwen3-VL, Gemma, ... GGUF)",
                   [](const ModelSpec& s, const RuntimeOptions& rt) { return std::make_shared<LlamaMtmdVerifier>(s, rt); });
#endif

    // Segmenters
    r.add_segmenter("none", "No object masks",
                    [](const ModelSpec&, const RuntimeOptions&) { return std::shared_ptr<ISegmenter>(); });
    r.add_segmenter("onnx_sam2", "SAM 2 / 2.1 promptable segmentation (ONNX Runtime)",
                    [](const ModelSpec& s, const RuntimeOptions& rt) { return std::make_shared<Sam2Segmenter>(s, rt); });

    // Transcribers
    r.add_transcriber("none", "No speech transcript",
                      [](const ModelSpec&, const RuntimeOptions&) { return std::shared_ptr<ITranscriber>(); });
#if EMAI_WITH_WHISPER
    r.add_transcriber("whisper_cpp", "whisper.cpp speech recognition (ggml Whisper models)",
                      [](const ModelSpec& s, const RuntimeOptions& rt) { return std::make_shared<WhisperTranscriber>(s, rt); });
#endif
}

}  // namespace emai
