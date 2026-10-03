#include "pipeline/search_job.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <set>
#include <unordered_map>
#include <unordered_set>

#include "analysis/annotations.h"
#include "analysis/bm25.h"
#include "common/log.h"
#include "common/strings.h"
#include "index/fingerprint.h"
#include "index/search_index.h"
#include "index/video_index.h"
#include "scoring/concept_scorer.h"
#include "temporal/segments.h"
#include "tokenize/unicode.h"

namespace emai {
namespace {

constexpr double kVisualWeight = 0.8;  // visual evidence alone ranks below a described match
constexpr size_t kMaxMatchesPerHit = 6;

struct SearchVideo {
    std::string path;
    VideoStore store;
    SearchIndex::Media* media = nullptr;  // kind, length and frame embeddings
};

struct Match {
    std::string kind;  // scene | speech | tag | safety | visual
    std::string text;
    std::string annotation;
    double start = 0, end = 0;
    double score = 0;
};

struct Hit {
    size_t video = 0;
    double start = 0, end = 0;
    double lexical = 0, visual = 0;
    std::vector<Match> matches;

    double score() const { return 1.0 - (1.0 - lexical) * (1.0 - kVisualWeight * visual); }
};

// The media searched: the request's `videos` (paths, or {"path", "key"} when the caller knows
// the cache key, so no file is read), or with `"all": true` every analysed or indexed file in
// the cache, as it was recorded. Without either, every cached file that still exists.
std::vector<SearchVideo> resolve_videos(const Json& request, const JobContext& ctx, SearchIndex& index) {
    std::vector<SearchVideo> out;
    const fs::path& root = ctx.config->cache_dir;
    const Json videos = get_or<Json>(request, "videos", Json());
    if (videos.is_array()) {
        std::vector<std::string> keys;
        std::vector<std::string> paths;
        for (const Json& v : videos) {
            const std::string path = v.is_object() ? get_or<std::string>(v, "path", "") : v.get<std::string>();
            try {
                const Json& keyed = v.is_object() ? v : Json::object();
                keys.push_back(media_key(keyed, path_from_utf8(path)));
                paths.push_back(path);
            } catch (const Error& e) {
                log_warn("search: skipping {}: {}", path, e.what());
            }
        }
        const auto media = index.media(keys, ctx.encoder_key, ctx.shot_key);
        std::unordered_map<std::string, SearchIndex::Media*> by_key;
        for (SearchIndex::Media* m : media) by_key[m->key] = m;
        for (size_t i = 0; i < keys.size(); ++i) {
            const auto it = by_key.find(keys[i]);
            out.push_back({paths[i], VideoStore(root, keys[i]), it == by_key.end() ? nullptr : it->second});
        }
        return out;
    }
    const bool all = get_or(request, "all", false);
    for (SearchIndex::Media* m : index.all(ctx.encoder_key, ctx.shot_key)) {
        if (!all && !fs::exists(path_from_utf8(m->path))) continue;
        out.push_back({m->path, VideoStore(root, m->key), m});
    }
    return out;
}

// Lowercase words joined by single spaces (no stemming), for exact-phrase checks.
std::string lower_ascii_words(std::string_view s) {
    std::string out;
    std::u32string word;
    auto flush = [&] {
        if (word.empty()) return;
        if (!out.empty()) out += ' ';
        out += unicode::encode_utf8(word);
        word.clear();
    };
    for (char32_t c : unicode::decode_utf8(s)) {
        if (unicode::is_letter(c) || unicode::is_number(c)) {
            word.push_back(unicode::to_lower(c));
        } else {
            flush();
        }
    }
    flush();
    return out;
}

double overlap_ratio(const Hit& a, double start, double end) {
    const double inter = std::max(0.0, std::min(a.end, end) - std::max(a.start, start));
    const double shorter = std::max(1e-6, std::min(a.end - a.start, end - start));
    return inter / shorter;
}

}  // namespace

Json run_search_job(const Json& request, const JobContext& ctx, const EventSink& emit, const CancelToken& cancel) {
    const auto started = std::chrono::steady_clock::now();
    const std::string query = trim(get_or<std::string>(request, "query", ""));
    if (query.empty()) throw Error(ErrorCode::InvalidArgument, "search request needs a non-empty 'query'");
    const bool want_visual = get_or(request, "visual", true);
    const bool want_lexical = get_or(request, "lexical", true);
    const size_t limit = static_cast<size_t>(std::max(1, get_or(request, "limit", 100)));
    const double min_score = get_or(request, "min_score", 0.05);
    const auto kinds_list = get_or<std::vector<std::string>>(request, "kinds", {});
    const std::set<std::string> kinds(kinds_list.begin(), kinds_list.end());

    // Alternatives separated by '|' widen the lexical query too ("soccer | football").
    std::vector<std::string> terms;
    std::vector<std::string> phrases;
    for (const std::string& alt : split(query, '|')) {
        const std::string phrase = lower_ascii_words(alt);
        if (!phrase.empty()) phrases.push_back(phrase);
        for (std::string& t : search_terms(alt)) terms.push_back(std::move(t));
    }
    std::vector<std::string> unique_terms;
    for (const std::string& t : terms) {
        if (std::find(unique_terms.begin(), unique_terms.end(), t) == unique_terms.end()) unique_terms.push_back(t);
    }

    emit(events::progress("searching", 0.0));
    SearchIndex own_index(0);  // (jobs run without an engine in some tests)
    SearchIndex& index = ctx.search ? *ctx.search : own_index;
    if (!ctx.search) own_index.set_root(ctx.config->cache_dir);
    const std::lock_guard index_lock(index.mutex());
    std::vector<SearchVideo> videos = resolve_videos(request, ctx, index);

    // ---- lexical: one BM25 corpus over every annotation of every video ------------------------
    struct DocRef {
        size_t video;
        Annotation annotation;
        std::string haystack;  // lowercased words for phrase matching
    };
    std::vector<DocRef> docs;
    Bm25Index bm25;
    for (size_t v = 0; want_lexical && v < videos.size(); ++v) {
        std::shared_ptr<const AnalysisDocument> doc;
        try {
            doc = ctx.data ? ctx.data->analysis(videos[v].store)
                 : fs::exists(videos[v].store.analysis_file())
                     ? std::make_shared<const AnalysisDocument>(AnalysisDocument::load(videos[v].store.analysis_file()))
                     : nullptr;
        } catch (const Error& e) {
            log_warn("search: unreadable analysis for {}: {}", videos[v].path, e.what());
            continue;
        }
        if (!doc) continue;
        for (const Annotation& a : doc->annotations) {
            if (!kinds.empty() && !kinds.contains(a.kind)) continue;
            std::string text = a.text + " " + a.label + " " + a.category;
            for (const std::string& k : a.keywords) text += " " + k;
            if (a.data.is_object()) text += " " + get_or<std::string>(a.data, "setting", "");
            std::vector<std::string> doc_terms = search_terms(text);
            // Keywords are the model's own summary of the segment: count them twice.
            for (const std::string& k : a.keywords) {
                for (std::string& t : search_terms(k)) doc_terms.push_back(std::move(t));
            }
            bm25.add(doc_terms);
            docs.push_back({v, a, lower_ascii_words(text)});
        }
    }
    cancel.throw_if_cancelled();

    std::vector<Hit> raw;
    if (!unique_terms.empty()) {
        const auto found = bm25.search(unique_terms);
        const double best = found.empty() ? 1.0 : std::max(1e-9, found.front().score);
        for (const Bm25Index::Hit& f : found) {
            const DocRef& d = docs[f.doc];
            double coverage = static_cast<double>(f.matched_terms) / unique_terms.size();
            const bool phrase = std::any_of(phrases.begin(), phrases.end(), [&](const std::string& p) {
                return (" " + d.haystack + " ").find(" " + p + " ") != std::string::npos;
            });
            if (phrase) coverage = 1.0;
            double rel = coverage * coverage * (0.6 + 0.4 * f.score / best);
            if (phrase) rel = std::min(1.0, rel + 0.1);
            rel *= std::clamp(static_cast<double>(d.annotation.confidence), 0.5, 1.0);
            Hit h;
            h.video = d.video;
            h.start = d.annotation.start;
            h.end = d.annotation.end;
            h.lexical = rel;
            const std::string& text = d.annotation.text.empty() ? d.annotation.label : d.annotation.text;
            h.matches.push_back({d.annotation.kind, text, d.annotation.id, h.start, h.end, rel});
            raw.push_back(std::move(h));
        }
    }

    // ---- visual: frame embeddings of each video ------------------------------------------------
    if (want_visual && ctx.has_encoder() && (kinds.empty() || kinds.contains("visual"))) {
        const auto prompts = expand_prompts(query, ctx.encoder_info.prompt_templates);
        const Matrix prompt_emb = ctx.text_cache->encode(ctx.encoder, ctx.text_key, prompts);
        const std::vector<float> concept_vec = concept_vector(prompt_emb);
        const Json& cal = ctx.pipeline.scoring.calibration;
        const Calibration calibration = cal.is_object() ? Calibration::from_json(cal) : ctx.encoder_info.calibration;
        std::vector<std::string> bg_prompts = ctx.pipeline.scoring.background_prompts;
        if (bg_prompts.empty() && !ctx.pipeline.scoring.background_prompts_file.empty()) {
            const fs::path p = ctx.config->resource(ctx.pipeline.scoring.background_prompts_file);
            if (fs::exists(p)) {
                const Json j = parse_json(read_text_file(p), path_to_utf8(p));
                bg_prompts = j.is_array() ? j.get<std::vector<std::string>>()
                                          : get_or<std::vector<std::string>>(j, "prompts", {});
            }
        }
        const Matrix bg_emb =
            bg_prompts.empty() ? Matrix() : ctx.text_cache->encode(ctx.encoder, ctx.text_key, bg_prompts);
        // The background prompts' statistics are kept per frame; they change with these.
        std::string bg_text = ctx.text_key + "|" + std::to_string(static_cast<int>(calibration.type)) + "|" +
                              std::to_string(calibration.temperature);
        for (const std::string& b : bg_prompts) bg_text += "\n" + b;
        const uint64_t bg_id = std::hash<std::string>{}(bg_text);
        size_t next_report = 0;
        for (size_t v = 0; v < videos.size(); ++v) {
            if (v >= next_report) {  // a few progress events, not one per file
                cancel.throw_if_cancelled();
                emit(events::progress("searching", static_cast<double>(v) / videos.size()));
                next_report = v + std::max<size_t>(1, videos.size() / 20);
            }
            SearchIndex::Media* m = videos[v].media;
            if (!m || !m->indexed) continue;
            std::shared_ptr<const EmbeddingIndex> loaded;
            if (!m->resident) {  // beyond the memory budget: read for this search
                try {
                    loaded = ctx.load_embeddings(videos[v].store);
                } catch (const Error& e) {
                    log_warn("search: unreadable index for {}: {}", videos[v].path, e.what());
                    continue;
                }
            }
            const auto probs =
                SearchIndex::score(*m, concept_vec, bg_emb, bg_id, calibration, loaded ? &loaded->embeddings : nullptr);
            if (probs.empty()) continue;
            if (m->is_image) {
                // A still image is one frame: it matches as a whole or not at all.
                if (probs[0] >= ctx.pipeline.smoothing.threshold) {
                    Hit h;
                    h.video = v;
                    h.visual = probs[0];
                    h.matches.push_back({"visual", query, "", 0.0, 0.0, probs[0]});
                    raw.push_back(std::move(h));
                }
                continue;
            }
            const std::vector<double>& times = loaded ? loaded->times : m->times;
            const double fps = loaded ? loaded->fps : m->fps;
            const double duration = m->duration > 0 ? m->duration : times.back();
            const SegmentationResult seg = segment_scores(probs, times, duration, fps > 0 ? fps : 1.0, m->cuts,
                                                          ctx.pipeline.smoothing, ctx.pipeline.segments);
            for (const Segment& s : seg.segments) {
                Hit h;
                h.video = v;
                h.start = s.start;
                h.end = s.end;
                h.visual = s.confidence;
                h.matches.push_back({"visual", query, "", s.start, s.end, s.confidence});
                raw.push_back(std::move(h));
            }
        }
    }

    // ---- fuse: fold overlapping evidence into the strongest moment ------------------------------
    std::stable_sort(raw.begin(), raw.end(), [](const Hit& a, const Hit& b) { return a.score() > b.score(); });
    std::vector<Hit> hits;
    for (Hit& h : raw) {
        Hit* host = nullptr;
        for (Hit& k : hits) {
            // (Image hits have no duration: all evidence for one image folds together.)
            const bool still = k.end <= k.start && h.end <= h.start;
            if (k.video == h.video && (still || overlap_ratio(k, h.start, h.end) >= 0.5)) {
                host = &k;
                break;
            }
        }
        if (!host) {
            hits.push_back(std::move(h));
            continue;
        }
        // Independent evidence for the same moment: lexical and visual combine, repeats count once.
        host->lexical = std::max(host->lexical, h.lexical);
        host->visual = std::max(host->visual, h.visual);
        if (host->matches.size() < kMaxMatchesPerHit) host->matches.push_back(std::move(h.matches.front()));
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Hit& a, const Hit& b) { return a.score() > b.score(); });

    Json out = Json::array();
    for (const Hit& h : hits) {
        if (out.size() >= limit || h.score() < min_score) break;
        std::set<std::string> sources;
        Json matches = Json::array();
        for (const Match& m : h.matches) {
            sources.insert(m.kind);
            matches.push_back({{"kind", m.kind},
                               {"text", m.text},
                               {"annotation", m.annotation},
                               {"start", m.start},
                               {"end", m.end},
                               {"score", m.score}});
        }
        const SearchVideo& sv = videos[h.video];
        const bool image = sv.media && sv.media->is_image;
        out.push_back({{"video", sv.path},
                       {"key", sv.store.fingerprint()},
                       {"media", image ? "image" : "video"},
                       {"start", h.start},
                       {"end", h.end},
                       {"score", std::round(h.score() * 1000.0) / 1000.0},
                       {"lexical", h.lexical},
                       {"visual", h.visual},
                       {"sources", sources},
                       {"title", h.matches.front().text},
                       {"matches", matches}});
    }
    emit(events::progress("searching", 1.0));
    const double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - started).count();
    return Json{{"query", query},
                {"terms", unique_terms},
                {"hits", out},
                {"videos_searched", videos.size()},
                {"annotations_searched", docs.size()},
                {"elapsed_sec", elapsed}};
}

}  // namespace emai
