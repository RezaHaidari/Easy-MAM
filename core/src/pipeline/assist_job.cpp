#include "pipeline/assist_job.h"

#include "decode/ffmpeg_frame_source.h"
#include "decode/image_decode.h"
#include "generate/generate_text.h"
#include "generate/text_generator.h"

namespace emai {

Json run_generate_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    GenerateRequest g = parse_generate_request(request);
    if (const std::string image = get_or<std::string>(request, "image", ""); !image.empty()) {
        const fs::path file = path_from_utf8(image);
        if (!fs::exists(file)) throw Error(ErrorCode::NotFound, "image not found: " + image);
        VideoInfo info;
        g.images.push_back(
            {0.0, decode_image(*ctx.registry, ctx.pipeline.indexing, file, ctx.pipeline.images.decode_max_side, info)});
    }
    cancel.throw_if_cancelled();

    emit(events::progress("loading_generator", 0.0));
    if (!ctx.generator) throw Error(ErrorCode::Unsupported, "text generation is not available");
    const std::shared_ptr<IVerifier> model = ctx.generator(get_or<Json>(request, "model", Json()));
    if (!model) throw Error(ErrorCode::Unsupported, "no language model is configured (models.verifier)");
    ITextGenerator* generator = model->text_generator();
    if (!generator) throw Error(ErrorCode::Unsupported, "model '" + model->id() + "' cannot generate text");
    if (!g.images.empty() && !generator->supports_images()) {
        throw Error(ErrorCode::Unsupported, "model '" + model->id() + "' cannot see images");
    }

    emit(events::progress("generating", 0.0));
    const GenerateOutcome out = generator->generate_text(
        g, [&](std::string_view text) { emit(Json{{"type", "text"}, {"text", std::string(text)}}); }, cancel);
    return Json{{"text", out.text},
                {"tokens", out.tokens},
                {"prompt_tokens", out.prompt_tokens},
                {"finish", out.finish},
                {"model", model->id()}};
}

Json run_transcribe_job(const Json& request, const std::vector<float>& pcm, const JobContext& ctx,
                        const EventSink& emit, const CancelToken& cancel) {
    const std::string language = get_or<std::string>(request, "language", "auto");
    const std::string audio = get_or<std::string>(request, "audio", "");
    if (pcm.empty() && audio.empty()) throw Error(ErrorCode::InvalidArgument, "transcribe needs samples or 'audio'");

    emit(events::progress("loading_transcriber", 0.0));
    const std::shared_ptr<ITranscriber> transcriber = ctx.transcriber ? ctx.transcriber() : nullptr;
    if (!transcriber) throw Error(ErrorCode::Unsupported, "no speech model is configured (models.transcriber)");

    std::vector<float> decoded;
    if (pcm.empty()) {
        const fs::path file = path_from_utf8(audio);
        if (!fs::exists(file)) throw Error(ErrorCode::NotFound, "audio not found: " + audio);
        decoded = decode_audio_file(file, transcriber->sample_rate(),
                                    [&](double f) { emit(events::progress("audio", f)); }, cancel);
    }
    const std::vector<float>& samples = pcm.empty() ? decoded : pcm;

    const Transcript t = transcriber->transcribe_detailed(
        samples, language, [&](double f) { emit(events::progress("speech", f)); }, cancel);
    Json segments = Json::array();
    for (const TranscriptSegment& s : t.segments) {
        segments.push_back({{"start", s.start}, {"end", std::max(s.end, s.start)}, {"text", s.text}});
    }
    return Json{{"segments", segments},
                {"language", t.language.empty() ? Json() : Json(t.language)},
                {"duration_sec", static_cast<double>(samples.size()) / transcriber->sample_rate()},
                {"model", transcriber->id()}};
}

}  // namespace emai
