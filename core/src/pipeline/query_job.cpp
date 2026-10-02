#include "pipeline/query_job.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <format>
#include <numeric>

#include "common/log.h"
#include "common/strings.h"
#include "index/fingerprint.h"
#include "index/video_index.h"
#include "scoring/concept_scorer.h"
#include "temporal/segments.h"
#include "verify/verify_prompt.h"

namespace emai {
namespace {

std::vector<std::string> background_prompts(const JobContext& ctx) {
    const ScoringOptions& s = ctx.pipeline.scoring;
    if (!s.background_prompts.empty()) return s.background_prompts;
    if (s.background_prompts_file.empty()) return {};
    const fs::path p = ctx.config->resource(s.background_prompts_file);
    if (!fs::exists(p)) {
        log_warn("background prompts file not found: {}", path_to_utf8(p));
        return {};
    }
    const Json j = parse_json(read_text_file(p), path_to_utf8(p));
    return j.is_array() ? j.get<std::vector<std::string>>() : get_or<std::vector<std::string>>(j, "prompts", {});
}

Calibration resolve_calibration(const JobContext& ctx) {
    const Json& c = ctx.pipeline.scoring.calibration;
    if (c.is_object()) return Calibration::from_json(c);
    return ctx.encoder_info.calibration;  // "model"
}

std::string load_verify_prompt(const JobContext& ctx) {
    const fs::path p = ctx.config->resource(ctx.pipeline.verification.prompt_file);
    if (fs::exists(p)) return read_text_file(p);
    return "Is \"{{query}}\" visible in these frames from {{start}} to {{end}}? Answer with JSON "
           "{\"verdict\": \"yes|partial|no\", \"start\": seconds, \"end\": seconds, \"confidence\": 0-1, "
           "\"caption\": \"one sentence\"}.";
}

// Downsample a series for display, keeping peaks visible (max per bucket).
Json series_json(const std::vector<double>& times, const std::vector<float>& a, const std::vector<float>& b,
                 size_t max_points) {
    Json jt = Json::array(), ja = Json::array(), jb = Json::array();
    const size_t n = times.size();
    const size_t bucket = std::max<size_t>(1, (n + max_points - 1) / max_points);
    for (size_t i = 0; i < n; i += bucket) {
        const size_t e = std::min(n, i + bucket);
        jt.push_back(std::round(times[i] * 100.0) / 100.0);
        ja.push_back(std::round(*std::max_element(a.begin() + static_cast<std::ptrdiff_t>(i), a.begin() + static_cast<std::ptrdiff_t>(e)) * 1000.0f) / 1000.0f);
        jb.push_back(std::round(*std::max_element(b.begin() + static_cast<std::ptrdiff_t>(i), b.begin() + static_cast<std::ptrdiff_t>(e)) * 1000.0f) / 1000.0f);
    }
    return Json{{"type", "scores"}, {"times", jt}, {"probs", ja}, {"smoothed", jb}};
}

Json segments_json(const std::vector<SegmentRecord>& records) {
    Json arr = Json::array();
    for (const auto& r : records) arr.push_back(r.to_json());
    return arr;
}

std::vector<double> verify_times(double start, double end, int n) {
    const double dur = std::max(0.0, end - start);
    n = std::clamp(static_cast<int>(std::floor(dur / 0.5)), 1, n);
    std::vector<double> t;
    for (int k = 0; k < n; ++k) t.push_back(start + (k + 0.5) * dur / n);
    return t;
}

}  // namespace

Json run_query_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    const auto started = std::chrono::steady_clock::now();
    const std::string video_str = get_or<std::string>(request, "video", "");
    const std::string query = trim(get_or<std::string>(request, "query", ""));
    if (video_str.empty()) throw Error(ErrorCode::InvalidArgument, "query request needs 'video'");
    if (query.empty()) throw Error(ErrorCode::InvalidArgument, "query request needs a non-empty 'query'");
    if (!ctx.has_encoder()) {
        throw Error(ErrorCode::InvalidArgument, "no frame encoder model is configured (models.frame_encoder)");
    }
    const bool want_verify = get_or(request, "verify", ctx.pipeline.verification.enabled);
    const fs::path video = path_from_utf8(video_str);

    // ---- load the index ---------------------------------------------------------------------
    emit(events::progress("scoring", 0.0));
    const VideoStore store(ctx.config->cache_dir, media_key(request, video));
    if (!store.has_record()) throw Error(ErrorCode::NotIndexed, "video is not indexed yet");
    const VideoRecord record = store.load_record();
    const auto index_ptr = ctx.load_embeddings(store);
    const EmbeddingIndex& index = *index_ptr;
    const std::vector<double> cuts = store.has_shots(ctx.shot_key) ? store.load_shots(ctx.shot_key) : std::vector<double>{};
    const double duration = record.info.duration_sec > 0 ? record.info.duration_sec
                                                         : (index.times.empty() ? 0.0 : index.times.back());
    cancel.throw_if_cancelled();

    // ---- stage 1: embedding similarity ------------------------------------------------------
    const auto prompts = expand_prompts(query, ctx.encoder_info.prompt_templates);
    const Matrix prompt_emb = ctx.text_cache->encode(ctx.encoder, ctx.text_key, prompts);
    const std::vector<float> concept_vec = concept_vector(prompt_emb);
    const auto bg_prompts = background_prompts(ctx);
    const Matrix bg_emb = bg_prompts.empty() ? Matrix() : ctx.text_cache->encode(ctx.encoder, ctx.text_key, bg_prompts);
    if (concept_vec.size() != static_cast<size_t>(index.embeddings.cols)) {
        throw Error(ErrorCode::NotIndexed, "index was built with a different encoder dimension; re-index the video");
    }
    const std::vector<float> probs = score_frames(index.embeddings, concept_vec, bg_emb, resolve_calibration(ctx));

    // ---- stage 2: temporal smoothing and segmentation ---------------------------------------
    const SegmentationResult seg = segment_scores(probs, index.times, duration, index.fps > 0 ? index.fps : 1.0, cuts,
                                                  ctx.pipeline.smoothing, ctx.pipeline.segments);
    emit(series_json(index.times, probs, seg.smoothed, 1500));

    std::vector<SegmentRecord> records;
    for (size_t i = 0; i < seg.segments.size(); ++i) {
        const Segment& s = seg.segments[i];
        SegmentRecord r;
        r.id = std::format("seg-{}", i + 1);
        r.start = s.start;
        r.end = s.end;
        r.confidence = s.confidence;
        r.peak = s.peak;
        records.push_back(r);
    }
    emit(Json{{"type", "segments"}, {"phase", "candidates"}, {"segments", segments_json(records)}});
    cancel.throw_if_cancelled();

    // ---- stage 3: VLM verification of the best candidates -----------------------------------
    int verified = 0, rejected = 0;
    bool verification_ran = false;
    if (want_verify && !records.empty() && ctx.pipeline.verification.max_segments > 0) {
        std::shared_ptr<IVerifier> verifier;
        try {
            emit(events::progress("loading_verifier", 0.0));
            verifier = ctx.verifier ? ctx.verifier() : nullptr;
        } catch (const Error& e) {
            emit(Json{{"type", "warning"}, {"message", std::string("verifier could not be loaded: ") + e.what()}});
        }
        if (!verifier) {
            emit(Json{{"type", "warning"}, {"message", "no verifier model is configured; results are unverified"}});
        } else {
            verification_ran = true;
            std::vector<size_t> order(records.size());
            std::iota(order.begin(), order.end(), 0);
            std::stable_sort(order.begin(), order.end(),
                             [&](size_t a, size_t b) { return records[a].confidence > records[b].confidence; });
            order.resize(std::min(order.size(), static_cast<size_t>(ctx.pipeline.verification.max_segments)));

            auto source = ctx.registry->create_frame_source(ctx.pipeline.indexing);
            source->open(ctx.analysis_media(store, video));
            const std::string prompt_template = load_verify_prompt(ctx);
            for (size_t k = 0; k < order.size(); ++k) {
                cancel.throw_if_cancelled();
                SegmentRecord& r = records[order[k]];
                emit(events::progress("verifying", static_cast<double>(k) / order.size(),
                                      {{"done", k}, {"total", order.size()}, {"segment", r.id}}));
                VerifyRequest vr;
                vr.query = query;
                vr.start_sec = r.start;
                vr.end_sec = r.end;
                vr.prompt_template = prompt_template;
                try {
                    for (Frame& f :
                         source->grab(verify_times(r.start, r.end, ctx.pipeline.verification.frames_per_segment),
                                      ctx.pipeline.verification.image_max_side, cancel)) {
                        vr.frames.push_back({f.time_sec, std::move(f.image)});
                    }
                    if (vr.frames.empty()) throw Error(ErrorCode::Decode, "no frames could be decoded for this segment");
                    const VerifyResult res = verifier->verify(vr, cancel);
                    r.caption = res.caption;
                    r.verifier_confidence = res.confidence;
                    if (res.verdict == Verdict::No) {
                        r.status = "rejected";
                        ++rejected;
                    } else {
                        r.status = "verified";
                        ++verified;
                        if (res.verdict == Verdict::Partial && ctx.pipeline.verification.refine_bounds) {
                            r.refined = res.start_sec > r.start + 1e-3 || res.end_sec < r.end - 1e-3;
                            r.start = res.start_sec;
                            r.end = res.end_sec;
                        }
                    }
                } catch (const Cancelled&) {
                    throw;
                } catch (const Error& e) {
                    log_warn("verification of {} failed: {}", r.id, e.what());
                    emit(Json{{"type", "warning"}, {"message", std::string("verification failed for one segment: ") + e.what()}});
                }
                emit(Json{{"type", "segment"}, {"segment", r.to_json()}});
            }
            emit(events::progress("verifying", 1.0, {{"done", order.size()}, {"total", order.size()}}));
        }
    }

    const double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
    return Json{{"query", query},
                {"prompts", prompts},
                {"duration", duration},
                {"fps", index.fps},
                {"encoder", ctx.encoder_key},
                {"verified", verification_ran},
                {"segments", segments_json(records)},
                {"stats", {{"candidates", records.size()}, {"verified", verified}, {"rejected", rejected}}},
                {"elapsed_sec", elapsed}};
}

}  // namespace emai
