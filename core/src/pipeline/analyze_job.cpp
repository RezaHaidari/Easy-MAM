#include "pipeline/analyze_job.h"

#include <algorithm>
#include <chrono>
#include <format>
#include <future>
#include <set>

#include "analysis/analysis_windows.h"
#include "analysis/annotations.h"
#include "analysis/vocabulary.h"
#include "common/log.h"
#include "describe/scene_describer.h"
#include "index/fingerprint.h"
#include "index/video_index.h"
#include "scoring/concept_scorer.h"
#include "temporal/segments.h"

namespace emai {
namespace {

const std::vector<std::string> kAllStages{"tags", "speech", "scenes"};

std::string fallback_describe_prompt() {
    return "Describe frames {{frames}} of this video segment ({{start}} - {{end}}) as JSON with the keys summary, "
           "setting, actions, people, animals, objects, text, sport, teams, score, safety and tags.";
}

struct StageRun {
    const JobContext& ctx;
    const EventSink& emit;
    const CancelToken& cancel;
    AnalysisDocument& doc;
    const std::function<void()>& save;
    int next_id = 1;

    void add(Annotation a) {
        a.id = std::format("{}-{}", a.source, next_id++);
        emit(Json{{"type", "annotation"}, {"annotation", a.to_json()}});
        doc.annotations.push_back(std::move(a));
    }
    void warn(const std::string& message) {
        log_warn("analysis: {}", message);
        emit(Json{{"type", "warning"}, {"message", message}});
    }
};

// ---- tags: vocabulary scan over the frame embeddings ---------------------------------------

std::vector<std::string> entry_prompts(const VocabularyEntry& e, const Vocabulary& v) {
    if (!e.prompts.empty()) return e.prompts;
    std::vector<std::string> out;
    for (const std::string& t : v.templates) {
        const auto pos = t.find("{}");
        out.push_back(pos == std::string::npos ? t + " " + e.name : t.substr(0, pos) + e.name + t.substr(pos + 2));
    }
    return out;
}

}  // namespace

std::optional<TagConcepts> load_tag_concepts(const JobContext& ctx, std::string& why_not) {
    if (!ctx.has_encoder()) {
        why_not = "no frame encoder is configured";
        return std::nullopt;
    }
    const fs::path vocab_path = ctx.config->resource(ctx.pipeline.analysis.vocabulary_file);
    if (!fs::exists(vocab_path)) {
        why_not = "vocabulary not found: " + path_to_utf8(vocab_path);
        return std::nullopt;
    }
    TagConcepts out{Vocabulary::load(vocab_path), Matrix()};
    // Concept vector per entry (prompt ensemble), all prompts encoded in one batch.
    std::vector<std::string> all_prompts;
    std::vector<size_t> first_prompt{0};
    for (const VocabularyEntry& e : out.vocab.entries) {
        for (std::string& p : entry_prompts(e, out.vocab)) all_prompts.push_back(std::move(p));
        first_prompt.push_back(all_prompts.size());
    }
    if (all_prompts.empty()) return out;
    // Cached on disk after the first run: the text encoder is usually not loaded at all.
    const Matrix prompt_emb = ctx.text_cache->encode(ctx.encoder, ctx.text_key, all_prompts);
    for (size_t e = 0; e < out.vocab.entries.size(); ++e) {
        Matrix part(static_cast<int>(first_prompt[e + 1] - first_prompt[e]), prompt_emb.cols);
        for (int r = 0; r < part.rows; ++r) {
            const auto src = prompt_emb.row(static_cast<int>(first_prompt[e]) + r);
            std::copy(src.begin(), src.end(), part.row(r).begin());
        }
        const std::vector<float> v = concept_vector(part);
        if (out.concepts.rows == 0) out.concepts.cols = static_cast<int>(v.size());
        out.concepts.data.insert(out.concepts.data.end(), v.begin(), v.end());
        ++out.concepts.rows;
    }
    return out;
}

namespace {

bool run_tags(StageRun& run, const EmbeddingIndex& index, const std::vector<double>& cuts, double duration) {
    const JobContext& ctx = run.ctx;
    const AnalysisOptions& opt = ctx.pipeline.analysis;
    const size_t n_frames = index.times.size();
    if (n_frames == 0) return true;
    run.emit(events::progress("tags", 0.0));
    std::string why_not;
    std::optional<TagConcepts> loaded = load_tag_concepts(ctx, why_not);
    if (!loaded) {
        run.warn("tag scan skipped: " + why_not);
        return false;
    }
    const Vocabulary& vocab = loaded->vocab;
    const Matrix& concepts = loaded->concepts;
    const size_t n_entries = vocab.entries.size();
    if (n_entries == 0) return true;
    run.cancel.throw_if_cancelled();
    if (concepts.cols != index.embeddings.cols) {
        throw Error(ErrorCode::NotIndexed, "index was built with a different encoder dimension; re-index the video");
    }
    run.emit(events::progress("tags", 0.3));

    // Raw similarities (frames x entries) for the per-frame top-k competition.
    std::vector<float> sims(n_frames * n_entries);
    for (size_t f = 0; f < n_frames; ++f) {
        const auto row = index.embeddings.row(static_cast<int>(f));
        for (size_t e = 0; e < n_entries; ++e) {
            const auto c = concepts.row(static_cast<int>(e));
            sims[f * n_entries + e] = dot(row, c);
        }
    }
    const size_t k = std::min<size_t>(static_cast<size_t>(opt.tag_top_k), n_entries);
    std::vector<float> kth(n_frames);  // k-th best similarity per frame
    for (size_t f = 0; f < n_frames; ++f) {
        std::vector<float> r(sims.begin() + static_cast<std::ptrdiff_t>(f * n_entries),
                             sims.begin() + static_cast<std::ptrdiff_t>((f + 1) * n_entries));
        std::nth_element(r.begin(), r.begin() + static_cast<std::ptrdiff_t>(k - 1), r.end(), std::greater<>());
        kth[f] = r[k - 1];
    }

    const Calibration calibration = ctx.pipeline.scoring.calibration.is_object()
                                        ? Calibration::from_json(ctx.pipeline.scoring.calibration)
                                        : ctx.encoder_info.calibration;
    SmoothingOptions smoothing = ctx.pipeline.smoothing;
    smoothing.threshold = opt.tag_threshold;
    smoothing.enter = opt.tag_threshold;
    smoothing.exit = std::max(0.05, opt.tag_threshold - 0.15);
    SegmentOptions segments = ctx.pipeline.segments;
    segments.min_duration_sec = opt.tag_min_duration_sec;

    const Matrix no_background;
    for (size_t e = 0; e < n_entries; ++e) {
        run.cancel.throw_if_cancelled();
        const VocabularyEntry& entry = vocab.entries[e];
        std::vector<float> probs = score_frames(index.embeddings, concepts.row(static_cast<int>(e)), no_background, calibration);
        // Competition against the rest of the vocabulary suppresses generic matches.
        for (size_t f = 0; f < n_frames; ++f) {
            if (sims[f * n_entries + e] < kth[f]) probs[f] = 0.0f;
        }
        const SegmentationResult seg = segment_scores(probs, index.times, duration, index.fps > 0 ? index.fps : 1.0,
                                                      cuts, smoothing, segments);
        for (const Segment& s : seg.segments) {
            Annotation a;
            a.kind = entry.safety.empty() ? "tag" : "safety";
            a.source = "tags";
            a.start = s.start;
            a.end = s.end;
            a.confidence = s.confidence;
            a.text = entry.name;
            a.label = entry.safety.empty() ? entry.name : entry.safety;
            a.category = entry.category;
            a.keywords = {normalize_keyword(entry.name)};
            if (!entry.safety.empty()) a.keywords.push_back(normalize_keyword(entry.safety));
            run.add(std::move(a));
        }
        if (e % 16 == 0) run.emit(events::progress("tags", 0.3 + 0.7 * e / n_entries));
    }
    run.emit(events::progress("tags", 1.0));
    return true;
}

// ---- speech: audio -> transcript --------------------------------------------------------------

bool run_speech(StageRun& run, const fs::path& video, const std::string& language) {
    const JobContext& ctx = run.ctx;
    std::shared_ptr<ITranscriber> transcriber;
    try {
        run.emit(events::progress("loading_transcriber", 0.0));
        transcriber = ctx.transcriber ? ctx.transcriber() : nullptr;
    } catch (const Error& e) {
        run.warn(std::string("speech transcript skipped: ") + e.what());
        return false;
    }
    if (!transcriber) {
        run.warn("speech transcript skipped: no transcriber model is configured");
        return false;
    }
    auto source = ctx.registry->create_frame_source(ctx.pipeline.indexing);
    const VideoInfo info = source->open(video);
    if (!info.has_audio) return true;
    const std::vector<float> pcm = source->decode_audio(
        transcriber->sample_rate(), [&](double f) { run.emit(events::progress("audio", f)); }, run.cancel);
    if (pcm.empty()) return true;
    const auto segments = transcriber->transcribe(
        pcm, language, [&](double f) { run.emit(events::progress("speech", f)); }, run.cancel);
    for (const TranscriptSegment& s : segments) {
        Annotation a;
        a.kind = "speech";
        a.source = "speech";
        a.start = s.start;
        a.end = std::max(s.end, s.start + 0.1);
        a.confidence = 1.0f;
        a.text = s.text;
        run.add(std::move(a));
    }
    run.emit(events::progress("speech", 1.0));
    return true;
}

// ---- scenes: vision-language descriptions per window ------------------------------------------

bool run_scenes(StageRun& run, const fs::path& video, const std::vector<double>& cuts, double duration,
                const DepthOptions& depth) {
    const JobContext& ctx = run.ctx;
    std::shared_ptr<IVerifier> vlm;
    try {
        run.emit(events::progress("loading_describer", 0.0));
        vlm = ctx.verifier ? ctx.verifier() : nullptr;
    } catch (const Error& e) {
        run.warn(std::string("scene descriptions skipped: ") + e.what());
        return false;
    }
    ISceneDescriber* describer = vlm ? vlm->describer() : nullptr;
    if (!describer) {
        run.warn("scene descriptions skipped: no vision-language model is configured");
        return false;
    }
    const fs::path prompt_path = ctx.config->resource(ctx.pipeline.analysis.describe_prompt_file);
    const std::string prompt = fs::exists(prompt_path) ? read_text_file(prompt_path) : fallback_describe_prompt();

    const std::vector<TimeWindow> windows = plan_windows(duration, cuts, depth);
    auto source = ctx.registry->create_frame_source(ctx.pipeline.indexing);
    source->open(video);

    // Decodes one window's frames. A decode error is returned rather than thrown, so one
    // undecodable window does not cost the whole script; cancellation still throws.
    struct Grabbed {
        std::vector<VerifyFrame> frames;
        std::string error;
    };
    auto grab = [&](size_t i) {
        Grabbed g;
        const TimeWindow& w = windows[i];
        try {
            for (Frame& f : source->grab(spread_times(w.start, w.end, depth.frames),
                                         ctx.pipeline.verification.image_max_side, run.cancel)) {
                g.frames.push_back({f.time_sec, std::move(f.image)});
            }
        } catch (const Cancelled&) {
            throw;
        } catch (const Error& e) {
            g.error = e.what();
            source = ctx.registry->create_frame_source(ctx.pipeline.indexing);  // fresh decoder state
            source->open(video);
        }
        return g;
    };
    // Windows are described in batches: several at once when the model benefits (see
    // ISceneDescriber::parallelism, which can change as the model measures itself;
    // analysis.parallel_scenes caps it, 1 = one at a time).
    const int requested = ctx.pipeline.analysis.parallel_scenes;
    auto batch_size = [&] {
        const int p = describer->parallelism();
        return static_cast<size_t>(std::max(1, requested > 0 ? std::min(requested, p) : p));
    };
    auto grab_batch = [&](size_t first, size_t count) {
        std::vector<Grabbed> out;
        for (size_t i = first; i < std::min(windows.size(), first + count); ++i) out.push_back(grab(i));
        return out;
    };
    // The next batch is decoded on another thread while the model describes the current one.
    // (Declared after `source`, so it is waited for before the decoder goes away.)
    std::future<std::vector<Grabbed>> next;
    if (!windows.empty()) next = std::async(std::launch::async, grab_batch, size_t{0}, batch_size());

    auto add_scene = [&](const TimeWindow& w, const SceneDescription& d) {
        Annotation scene;
        scene.kind = "scene";
        scene.source = "scenes";
        scene.start = w.start;
        scene.end = w.end;
        scene.confidence = 1.0f;
        scene.text = d.summary;
        scene.category = d.sport;
        scene.keywords = d.keywords();
        scene.data = d.to_json();
        run.add(std::move(scene));
        for (const std::string& label : d.safety) {
            Annotation flag;
            flag.kind = "safety";
            flag.source = "scenes";
            flag.start = w.start;
            flag.end = w.end;
            flag.confidence = 1.0f;
            flag.label = label;
            flag.text = label;
            std::replace(flag.text.begin(), flag.text.end(), '_', ' ');
            flag.category = "safety";
            flag.keywords = {normalize_keyword(flag.text)};
            run.add(std::move(flag));
        }
    };

    size_t failed = 0, since_save = 0;
    for (size_t first = 0; first < windows.size();) {
        run.cancel.throw_if_cancelled();
        run.emit(events::progress("scenes", static_cast<double>(first) / windows.size(),
                                  {{"done", first}, {"total", windows.size()}}));
        std::vector<Grabbed> grabbed = next.get();
        const size_t following = first + grabbed.size();
        if (following < windows.size()) next = std::async(std::launch::async, grab_batch, following, batch_size());

        std::vector<DescribeRequest> requests;
        std::vector<size_t> window_of;
        for (size_t k = 0; k < grabbed.size(); ++k) {
            const TimeWindow& w = windows[first + k];
            if (!grabbed[k].error.empty()) {
                run.warn(std::format("frames at {:.1f}-{:.1f}s could not be decoded: {}", w.start, w.end, grabbed[k].error));
                ++failed;
                continue;
            }
            if (grabbed[k].frames.empty()) continue;
            DescribeRequest req;
            req.start_sec = w.start;
            req.end_sec = w.end;
            req.prompt_template = prompt;
            req.frames = std::move(grabbed[k].frames);
            requests.push_back(std::move(req));
            window_of.push_back(first + k);
        }
        first = following;
        if (requests.empty()) continue;
        const std::vector<DescribeOutcome> outcomes = describer->describe_batch(requests, run.cancel);
        for (size_t j = 0; j < outcomes.size() && j < window_of.size(); ++j) {
            const TimeWindow& w = windows[window_of[j]];
            if (!outcomes[j].description) {
                run.warn(std::format("description of {:.1f}-{:.1f}s failed: {}", w.start, w.end, outcomes[j].error));
                ++failed;
                continue;
            }
            add_scene(w, *outcomes[j].description);
        }
        since_save += requests.size();
        if (since_save >= 4) {
            run.save();
            since_save = 0;
        }
    }
    run.emit(events::progress("scenes", 1.0, {{"done", windows.size()}, {"total", windows.size()}}));
    if (!windows.empty() && failed == windows.size()) {
        throw Error(ErrorCode::Decode, "no segment of the video could be described (see the warnings)");
    }
    return true;
}

}  // namespace

Json load_analysis(const fs::path& cache_dir, const std::string& key) {
    const VideoStore store(cache_dir, key);
    const fs::path file = store.analysis_file();
    if (!fs::exists(file)) return Json();
    return AnalysisDocument::load(file).to_json();
}

Json run_analyze_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    const auto started = std::chrono::steady_clock::now();
    const std::string video_str = get_or<std::string>(request, "video", "");
    if (video_str.empty()) throw Error(ErrorCode::InvalidArgument, "analyze request needs 'video'");
    const fs::path video = path_from_utf8(video_str);
    const std::string depth_name = get_or<std::string>(request, "depth", "standard");
    const DepthOptions& depth = ctx.pipeline.analysis.depth(depth_name);
    std::vector<std::string> stages = get_or<std::vector<std::string>>(request, "stages", kAllStages);
    for (const std::string& s : stages) {
        if (std::find(kAllStages.begin(), kAllStages.end(), s) == kAllStages.end()) {
            throw Error(ErrorCode::InvalidArgument, "unknown analysis stage '" + s + "' (tags, speech, scenes)");
        }
    }
    const std::string language = get_or(request, "language", ctx.pipeline.analysis.speech_language);

    const VideoStore store(ctx.config->cache_dir, media_key(request, video));
    if (!store.has_record()) throw Error(ErrorCode::NotIndexed, "video is not indexed yet");
    const VideoRecord record = store.load_record();
    const std::vector<double> cuts = store.has_shots(ctx.shot_key) ? store.load_shots(ctx.shot_key) : std::vector<double>{};
    const double duration = record.info.duration_sec;

    const fs::path file = store.analysis_file();
    AnalysisDocument doc = fs::exists(file) ? AnalysisDocument::load(file) : AnalysisDocument{};
    doc.depth = depth_name;
    if (ctx.has_encoder()) doc.encoder = ctx.encoder_key;
    std::set<std::string> done_stages(doc.stages.begin(), doc.stages.end());
    const std::function<void()> save = [&] {
        doc.stages.assign(done_stages.begin(), done_stages.end());
        std::stable_sort(doc.annotations.begin(), doc.annotations.end(),
                         [](const Annotation& a, const Annotation& b) { return a.start < b.start; });
        doc.save(file);
    };

    StageRun run{ctx, emit, cancel, doc, save};
    std::vector<std::string> ran;
    try {
        for (const std::string& stage : stages) {
            // A stage that runs replaces its previous annotations; a skipped one keeps them.
            const auto split = std::stable_partition(doc.annotations.begin(), doc.annotations.end(),
                                                     [&](const Annotation& a) { return a.source != stage; });
            std::vector<Annotation> previous(std::make_move_iterator(split),
                                             std::make_move_iterator(doc.annotations.end()));
            doc.annotations.erase(split, doc.annotations.end());
            const size_t before = doc.annotations.size();
            bool completed = false;
            if (stage == "tags") {
                if (ctx.has_encoder() && store.has_embeddings(ctx.encoder_key)) {
                    completed = run_tags(run, *ctx.load_embeddings(store), cuts, duration);
                } else {
                    run.warn("tag scan skipped: the video has no index for the active frame encoder");
                }
            } else if (stage == "speech") {
                completed = run_speech(run, ctx.analysis_media(store, video, /*need_audio=*/true), language);
            } else {
                completed = run_scenes(run, ctx.analysis_media(store, video), cuts, duration, depth);
            }
            if (!completed) {
                for (Annotation& a : previous) doc.annotations.push_back(std::move(a));
                continue;
            }
            ran.push_back(stage);
            done_stages.insert(stage);
            log_info("analysis stage {}: {} annotations", stage, doc.annotations.size() - before);
            save();
        }
    } catch (const Cancelled&) {
        save();  // keep what finished
        throw;
    }
    save();

    Json counts = Json::object();
    for (const Annotation& a : doc.annotations) counts[a.kind] = get_or(counts, a.kind, 0) + 1;
    const double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
    return Json{{"video", video_str},  {"fingerprint", store.fingerprint()}, {"depth", depth_name},
                {"stages", ran},       {"counts", counts},                   {"analysis", doc.to_json()},
                {"elapsed_sec", elapsed}};
}

}  // namespace emai
