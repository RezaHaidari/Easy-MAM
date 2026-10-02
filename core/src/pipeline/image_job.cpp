#include "pipeline/image_job.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <format>

#include "analysis/annotations.h"
#include "common/log.h"
#include "decode/image_decode.h"
#include "describe/image_describer.h"
#include "index/fingerprint.h"
#include "index/video_index.h"
#include "pipeline/analyze_job.h"
#include "scoring/concept_scorer.h"

namespace emai {
namespace {

// Image tags: softmax temperature over cosine similarities, and the share of the
// probability mass an entry needs to count as present.
constexpr double kImageTagTemperature = 0.01;
constexpr float kImageTagMinShare = 0.12f;

std::string fallback_image_prompt() {
    return "Describe this image as JSON with the keys summary, setting, actions, people, animals, objects, text, sport, "
           "teams, score, safety and tags.";
}

std::string fallback_locate_prompt() {
    return "Locate every distinct visible object (up to {{max_objects}}). Output a JSON list of {\"bbox_2d\": "
           "[x1, y1, x2, y2] in 0-1000 coordinates, \"label\": short name}.";
}

}  // namespace

Json run_image_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    const auto started = std::chrono::steady_clock::now();
    const std::string image_str = get_or<std::string>(request, "image", "");
    if (image_str.empty()) throw Error(ErrorCode::InvalidArgument, "image request needs 'image'");
    const fs::path file = path_from_utf8(image_str);
    if (!fs::exists(file)) throw Error(ErrorCode::NotFound, "image not found: " + image_str);
    const std::string depth_name = get_or<std::string>(request, "depth", "standard");
    const ImageDepthOptions& depth = ctx.pipeline.images.depth(depth_name);
    const bool force = get_or(request, "force", false);

    // ---- decode (upright) and record ---------------------------------------------------------
    emit(events::progress("decoding", 0.0));
    VideoInfo info;
    const ImageRGB8 image =
        decode_image(*ctx.registry, ctx.pipeline.indexing, file, ctx.pipeline.images.decode_max_side, info);
    info.path = image_str;
    const VideoStore store(ctx.config->cache_dir, media_key(request, file));
    store.save_record(VideoRecord{store.fingerprint(), info, {}});
    cancel.throw_if_cancelled();

    AnalysisDocument doc;
    doc.depth = depth_name;
    int next_id = 1;
    auto add = [&](Annotation a) {
        a.id = std::format("{}-{}", a.source, next_id++);
        emit(Json{{"type", "annotation"}, {"annotation", a.to_json()}});
        doc.annotations.push_back(std::move(a));
    };
    auto warn = [&](const std::string& message) {
        log_warn("image: {}", message);
        emit(Json{{"type", "warning"}, {"message", message}});
    };

    // ---- embed: one row, so visual search and tags treat it like a video frame --------------
    std::shared_ptr<const EmbeddingIndex> index;
    if (ctx.has_encoder()) {
        doc.encoder = ctx.encoder_key;
        if (!force && store.has_embeddings(ctx.encoder_key)) {
            index = ctx.load_embeddings(store);
        } else {
            emit(events::progress("embedding", 0.0));
            const auto encoder = ctx.encoder();
            EmbeddingIndex fresh;
            fresh.encoder_key = ctx.encoder_key;
            fresh.fps = 1.0;
            fresh.times = {0.0};
            fresh.embeddings = encoder->encode_images({&image});
            store.save_embeddings(fresh);
            index = std::make_shared<const EmbeddingIndex>(std::move(fresh));
        }
        doc.stages.push_back("embed");
    } else {
        warn("visual search and tags skipped: no frame encoder is configured");
    }
    cancel.throw_if_cancelled();

    // ---- describe (+ locate objects) --------------------------------------------------------------
    std::vector<DetectedObject> objects;
    bool described = false;
    bool described_safety = false;  // the description carries trusted safety flags
    {
        emit(events::progress("loading_describer", 0.0));
        std::shared_ptr<IVerifier> vlm;
        bool vlm_failed = false;
        try {
            vlm = ctx.verifier ? ctx.verifier() : nullptr;
        } catch (const Error& e) {
            warn(std::string("description skipped: ") + e.what());
            vlm_failed = true;
        }
        IImageDescriber* describer = vlm ? vlm->image_describer() : nullptr;
        if (!describer) {
            if (!vlm_failed) warn("description skipped: no vision-language model is configured");
        } else {
            emit(events::progress("describing", 0.0));
            const fs::path prompt_path = ctx.config->resource(ctx.pipeline.images.prompt_file);
            ImageDescribeRequest req;
            req.image = {0.0, image};
            req.prompt_template = fs::exists(prompt_path) ? read_text_file(prompt_path) : fallback_image_prompt();
            const fs::path locate_path = ctx.config->resource(ctx.pipeline.images.locate_prompt_file);
            req.locate_template = fs::exists(locate_path) ? read_text_file(locate_path) : fallback_locate_prompt();
            req.with_objects = depth.objects && depth.max_objects > 0;
            req.max_objects = std::max(1, depth.max_objects);
            req.image_max_side = depth.image_max_side;
            try {
                ImageDescription d = describer->describe_image(req, cancel);
                described_safety = describer->reports_safety();
                if (!described_safety) d.scene.safety.clear();  // the frame encoder reports it below
                Annotation scene;
                scene.kind = "scene";
                scene.source = "describe";
                scene.confidence = 1.0f;
                scene.text = d.scene.summary;
                scene.category = d.scene.sport;
                scene.keywords = d.scene.keywords();
                scene.data = d.scene.to_json();
                add(std::move(scene));
                for (const std::string& label : d.scene.safety) {
                    Annotation flag;
                    flag.kind = "safety";
                    flag.source = "describe";
                    flag.confidence = 1.0f;
                    flag.label = label;
                    flag.text = label;
                    std::replace(flag.text.begin(), flag.text.end(), '_', ' ');
                    flag.category = "safety";
                    flag.keywords = {normalize_keyword(flag.text)};
                    add(std::move(flag));
                }
                objects = std::move(d.objects);
                doc.stages.push_back("describe");
                described = true;
            } catch (const Cancelled&) {
                throw;
            } catch (const Error& e) {
                warn(std::string("description failed: ") + e.what());
            }
        }
    }
    cancel.throw_if_cancelled();

    // ---- tags: the vocabulary scored on the image, when there is no description ---------------
    // (One frame against the whole vocabulary is noisy; the description's tags, objects,
    // people and actions are far better keywords, so these only stand in for them.)
    // With a description whose model does not report safety, only the safety entries are kept.
    if (!described_safety && index && !index->embeddings.data.empty()) {
        emit(events::progress("tags", 0.0));
        std::string why_not;
        if (auto loaded = load_tag_concepts(ctx, why_not)) {
            const AnalysisOptions& opt = ctx.pipeline.analysis;
            const Matrix& concepts = loaded->concepts;
            const size_t n = loaded->vocab.entries.size();
            if (n > 0 && concepts.cols == index->embeddings.cols) {
                // One image has no time to smooth over, so a tag must stand out against the
                // whole vocabulary: softmax of the similarities (SigLIP-style logit scale).
                const auto row = index->embeddings.row(0);
                std::vector<double> logits(n);
                double top = -1e30;
                for (size_t e = 0; e < n; ++e) {
                    logits[e] = dot(row, concepts.row(static_cast<int>(e))) / kImageTagTemperature;
                    top = std::max(top, logits[e]);
                }
                double sum = 0;
                for (double& l : logits) sum += (l = std::exp(l - top));
                std::vector<size_t> order(n);
                for (size_t e = 0; e < n; ++e) order[e] = e;
                std::sort(order.begin(), order.end(), [&](size_t a, size_t b) { return logits[a] > logits[b]; });
                const size_t k = std::min<size_t>(static_cast<size_t>(opt.tag_top_k), n);
                for (size_t r = 0; r < k; ++r) {
                    const size_t e = order[r];
                    const float p = static_cast<float>(logits[e] / sum);
                    if (p < kImageTagMinShare) break;
                    const VocabularyEntry& entry = loaded->vocab.entries[e];
                    if (described && entry.safety.empty()) continue;
                    Annotation a;
                    a.kind = entry.safety.empty() ? "tag" : "safety";
                    a.source = "tags";
                    a.confidence = p;
                    a.text = entry.name;
                    a.label = entry.safety.empty() ? entry.name : entry.safety;
                    a.category = entry.category;
                    a.keywords = {normalize_keyword(entry.name)};
                    if (!entry.safety.empty()) a.keywords.push_back(normalize_keyword(entry.safety));
                    add(std::move(a));
                }
                doc.stages.push_back("tags");
            }
        } else {
            warn("tags skipped: " + why_not);
        }
    }
    cancel.throw_if_cancelled();

    // ---- masks: the exact outline of every located object -----------------------------------------
    std::vector<ObjectMask> masks(objects.size());
    if (!objects.empty()) {
        emit(events::progress("loading_segmenter", 0.0));
        std::shared_ptr<ISegmenter> segmenter;
        bool failed_to_load = false;
        try {
            segmenter = ctx.segmenter ? ctx.segmenter() : nullptr;
        } catch (const Error& e) {
            warn(std::string("object masks skipped: ") + e.what());
            failed_to_load = true;
        }
        if (segmenter) {
            emit(events::progress("masking", 0.0, {{"done", 0}, {"total", objects.size()}}));
            std::vector<Box> boxes;
            for (const DetectedObject& o : objects) boxes.push_back(o.box);
            try {
                masks = segmenter->segment(image, boxes, ctx.pipeline.images.mask_max_side, cancel);
                doc.stages.push_back("masks");
            } catch (const Cancelled&) {
                throw;
            } catch (const Error& e) {
                warn(std::string("object masks failed: ") + e.what());
                masks.assign(objects.size(), ObjectMask{});
            }
        } else if (!failed_to_load) {
            warn("object masks skipped: no segmenter model is configured (boxes only)");
        }
        for (size_t i = 0; i < objects.size(); ++i) {
            const DetectedObject& o = objects[i];
            Annotation a;
            a.kind = "object";
            a.source = "objects";
            a.text = o.label;
            a.label = o.label;
            a.category = "object";
            a.confidence = masks[i].rle.empty() ? 0.5f : std::max(0.05f, masks[i].score);
            a.keywords = {normalize_keyword(o.label)};
            for (const std::string& k : o.keywords) {
                const std::string n = normalize_keyword(k);
                if (!n.empty() && std::find(a.keywords.begin(), a.keywords.end(), n) == a.keywords.end()) {
                    a.keywords.push_back(n);
                }
            }
            a.data = Json{{"box", o.box.to_json()}};
            if (!masks[i].rle.empty()) a.data["mask"] = masks[i].to_json();
            add(std::move(a));
        }
    }

    doc.save(store.analysis_file());
    Json counts = Json::object();
    for (const Annotation& a : doc.annotations) counts[a.kind] = get_or(counts, a.kind, 0) + 1;
    const double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
    log_info("analysed image {} ({} objects) in {:.1f} s", path_to_utf8(file.filename()), objects.size(), elapsed);
    emit(events::progress("done", 1.0));
    return Json{{"image", image_str},
                {"fingerprint", store.fingerprint()},
                {"info", info.to_json()},
                {"depth", depth_name},
                {"stages", doc.stages},
                {"counts", counts},
                {"analysis", doc.to_json()},
                {"elapsed_sec", elapsed}};
}

}  // namespace emai
