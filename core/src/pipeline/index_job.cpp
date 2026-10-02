#include "pipeline/index_job.h"

#include <atomic>
#include <chrono>
#include <cmath>
#include <format>
#include <thread>

#include "common/bounded_queue.h"
#include "common/log.h"
#include "index/fingerprint.h"
#include "index/video_index.h"

namespace emai {
namespace {

Json thumbnails_json(const VideoStore& store, const std::vector<Thumbnail>& thumbs) {
    Json out = Json::array();
    for (const Thumbnail& t : thumbs) {
        out.push_back({{"time_sec", t.time_sec}, {"path", path_to_utf8(store.dir() / path_from_utf8(t.file))}});
    }
    return out;
}

struct EmbedItem {
    double time_sec;
    ImageRGB8 image;
};

}  // namespace

Json run_index_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    const auto started = std::chrono::steady_clock::now();
    const std::string video_str = get_or<std::string>(request, "video", "");
    if (video_str.empty()) throw Error(ErrorCode::InvalidArgument, "index request needs 'video'");
    if (!ctx.has_encoder()) {
        throw Error(ErrorCode::InvalidArgument, "no frame encoder model is configured (models.frame_encoder)");
    }
    const bool force = get_or(request, "force", false);
    const fs::path video = path_from_utf8(video_str);
    const PipelineConfig& pc = ctx.pipeline;

    emit(events::progress("preparing", 0.0));
    auto source = ctx.registry->create_frame_source(pc.indexing);
    const VideoInfo info = source->open(video);
    const VideoStore store(ctx.config->cache_dir, media_key(request, video));

    // ---- proxy: a light copy for preview and for every later decode ------------------------
    const ProxyOptions& po = pc.indexing.proxy;
    std::string proxy_status = "disabled";
    if (po.enabled) {
        const bool rebuild = get_or(request, "rebuild_proxy", false);
        bool current = false;
        if (store.has_proxy() && !rebuild) {
            try {
                current = store.load_proxy().signature == proxy_signature(po);
            } catch (const Error&) {
                current = false;
            }
        }
        if (current) {
            proxy_status = "cached";
        } else if (rebuild || proxy_worthwhile(info, po)) {
            emit(events::progress("proxy", 0.0));
            const ProxyInfo built = build_proxy(
                video, store.proxy_file(), po, pc.indexing.hwaccel,
                [&](double f) { emit(events::progress("proxy", f)); }, cancel);
            store.save_proxy(built);
            proxy_status = "built";
        } else {
            store.remove_proxy();  // settings changed and the original is light enough now
            proxy_status = "not_needed";
        }
    }
    Json proxy_json;  // null when there is no proxy
    if (store.has_proxy()) {
        proxy_json = store.load_proxy().to_json();
        proxy_json["path"] = path_to_utf8(store.proxy_file());
        proxy_json["status"] = proxy_status;
    }
    const fs::path media = ctx.analysis_media(store, video);
    VideoInfo decode_info = info;
    if (media != video) {
        source = ctx.registry->create_frame_source(pc.indexing);
        decode_info = source->open(media);
    }

    const bool need_embed = force || !store.has_embeddings(ctx.encoder_key, pc.indexing.fps);
    const bool need_shots = force || !store.has_shots(ctx.shot_key);
    const bool need_record = force || !store.has_record();

    VideoRecord record;
    record.fingerprint = store.fingerprint();
    record.info = info;

    auto summary = [&](bool cached, size_t frames, const std::vector<double>& cuts, const std::vector<Thumbnail>& thumbs) {
        const double elapsed =
            std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
        return Json{{"fingerprint", store.fingerprint()},
                    {"cache_dir", path_to_utf8(store.dir())},
                    {"info", info.to_json()},
                    {"encoder", ctx.encoder_key},
                    {"frames", frames},
                    {"shots", cuts.size()},
                    {"cuts", cuts},
                    {"thumbnails", thumbnails_json(store, thumbs)},
                    {"cached", cached},
                    {"proxy", proxy_json},
                    {"proxy_status", proxy_status},
                    {"decoded_from", media == video ? "original" : "proxy"},
                    {"elapsed_sec", elapsed}};
    };

    if (!need_embed && !need_shots && !need_record) {
        const VideoRecord existing = store.load_record();
        return summary(true, ctx.load_embeddings(store)->times.size(), store.load_shots(ctx.shot_key),
                       existing.thumbnails);
    }

    // ---- set up the decode streams -----------------------------------------------------
    std::vector<StreamSpec> streams;
    int embed_stream = -1, shot_stream = -1, thumb_stream = -1;
    if (need_embed) {
        embed_stream = static_cast<int>(streams.size());
        streams.push_back({pc.indexing.fps, pc.indexing.decode_max_side, 0, 0});
    }
    std::unique_ptr<IShotDetector> detector;
    if (need_shots) {
        detector = ctx.registry->create_shot_detector(ctx.shot_spec, ctx.config->runtime);
        detector->begin(decode_info);
        shot_stream = static_cast<int>(streams.size());
        streams.push_back(detector->input_spec());
    }
    const auto& th = pc.indexing.thumbnails;
    if (need_record && th.enabled && info.width > 0 && info.height > 0) {
        const double interval = std::max(th.min_interval_sec, info.duration_sec / std::max(1, th.max_count));
        const int h = std::max(16, th.height);
        int w = static_cast<int>(std::lround(h * static_cast<double>(info.width) / info.height));
        w += w % 2;
        thumb_stream = static_cast<int>(streams.size());
        streams.push_back({1.0 / std::max(0.1, interval), 0, w, h});
    }

    // ---- embedding worker (overlaps inference with decoding) ---------------------------
    // The encoder is loaded only now that frames really have to be embedded.
    const std::shared_ptr<IEmbeddingModel> encoder = need_embed ? ctx.encoder() : nullptr;
    const int batch_size = encoder ? encoder->batch_size() : 8;
    BoundedQueue<EmbedItem> queue(static_cast<size_t>(std::max(8, batch_size * 4)));
    EmbeddingIndex index;
    index.encoder_key = ctx.encoder_key;
    index.fps = pc.indexing.fps;
    std::atomic<size_t> embedded{0};
    std::exception_ptr worker_error;
    std::atomic<bool> worker_failed{false};
    std::thread worker;
    if (need_embed) {
        worker = std::thread([&] {
            try {
                std::vector<EmbedItem> batch;
                auto flush = [&] {
                    if (batch.empty()) return;
                    cancel.throw_if_cancelled();
                    std::vector<const ImageRGB8*> ptrs;
                    for (const auto& item : batch) ptrs.push_back(&item.image);
                    index.embeddings.append_rows(encoder->encode_images(ptrs));
                    for (const auto& item : batch) index.times.push_back(item.time_sec);
                    embedded += batch.size();
                    batch.clear();
                };
                while (auto item = queue.pop()) {
                    batch.push_back(std::move(*item));
                    if (static_cast<int>(batch.size()) >= batch_size) flush();
                }
                flush();
            } catch (...) {
                worker_error = std::current_exception();
                worker_failed = true;
                queue.close();
            }
        });
    }
    auto join_worker = [&] {
        queue.close();
        if (worker.joinable()) worker.join();
    };

    std::vector<Thumbnail> thumbs;
    try {
        source->decode(
            streams,
            [&](Frame&& f) {
                if (worker_failed) throw Error(ErrorCode::Internal, "embedding worker stopped");
                if (f.stream == embed_stream) {
                    queue.push({f.time_sec, std::move(f.image)});
                } else if (f.stream == shot_stream) {
                    detector->push(f);
                } else if (f.stream == thumb_stream) {
                    const std::string file = store.write_thumbnail(f.image, std::format("{:05}.jpg", thumbs.size()));
                    thumbs.push_back({f.time_sec, file});
                }
            },
            [&](double fraction) {
                emit(events::progress("indexing", fraction * 0.98, {{"frames", embedded.load()}}));
            },
            cancel);
    } catch (...) {
        join_worker();
        if (worker_error) std::rethrow_exception(worker_error);
        throw;
    }
    join_worker();
    if (worker_error) std::rethrow_exception(worker_error);
    cancel.throw_if_cancelled();

    // ---- persist -------------------------------------------------------------------------
    emit(events::progress("saving", 0.99));
    std::vector<double> cuts;
    if (need_shots) {
        cuts = detector->finish();
        store.save_shots(ctx.shot_key, cuts);
    } else {
        cuts = store.load_shots(ctx.shot_key);
    }
    size_t frames = 0;
    if (need_embed) {
        if (index.times.empty()) throw Error(ErrorCode::Decode, "no frames could be decoded from the video");
        store.save_embeddings(index);
        frames = index.times.size();
    } else {
        frames = ctx.load_embeddings(store)->times.size();
    }
    if (need_record) {
        record.thumbnails = thumbs;
        store.save_record(record);
    } else {
        record = store.load_record();
    }
    log_info("indexed {} ({} frames, {} cuts)", path_to_utf8(video.filename()), frames, cuts.size());
    return summary(false, frames, cuts, record.thumbnails);
}

}  // namespace emai
