// emai_cli - headless access to the Easy MAM AI engine.
//
//   emai_cli probe <video>
//   emai_cli backends
//   emai_cli index  [options] <video> [--force]
//   emai_cli query  [options] <video> <text> [--no-verify]
//   emai_cli analyze [options] <video> [--depth quick|standard|deep]   (writes the time-coded script)
//   emai_cli search [options] <text> [video ...]                     (library-wide hybrid search)
//   emai_cli image  [options] <image> [--depth quick|standard|deep]  (tags, description, objects + masks)
//   emai_cli eval   [options] <annotations.json> [--no-verify]
//   emai_cli validate-model <model-dir>
//   emai_cli tokenize <model-dir> <text>      (token ids of a frame encoder's tokenizer)
//   emai_cli externalize <model.onnx>         (move weights to a memory-mapped side file)
//
// options:
//   --config <engine.json>   engine configuration (see docs/configuration.md)
//   --cache <dir>            override cache_dir
//   --resources <dir>        override resources_dir (prompts)
//   --encoder <model-dir>    override models.frame_encoder
//   --verifier <model-dir>   override models.verifier ("none" disables)
//   --transcriber <dir>      override models.transcriber ("none" disables)
//   --segmenter <dir>        override models.segmenter ("none" disables)
//   --set <json>             merge-patch applied to the engine config
//   --events                 print every job event as a JSON line

#include <condition_variable>
#include <format>
#include <cstdio>
#include <iostream>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

#include "embed/onnx_external.h"
#include "common/error.h"
#include "common/fs.h"
#include "common/strings.h"
#include "config/engine_config.h"
#include "engine/engine.h"
#include "segment/segmenter.h"
#include "eval/metrics.h"
#include "registry/registry.h"
#include "tokenize/unicode.h"

using namespace emai;

namespace {

struct Args {
    std::string command;
    std::vector<std::string> positional;
    std::string config, cache, resources, encoder, verifier, transcriber, segmenter, set, depth = "standard";
    bool events = false, force = false, no_verify = false;
};

[[noreturn]] void usage() {
    std::cerr << "usage: emai_cli <probe|backends|index|query|analyze|image|search|eval|validate-model|tokenize> [options] ...\n"
                 "see the header of tools/cli/emai_cli.cpp or docs/building.md\n";
    std::exit(2);
}

Args parse_args(int argc, char** argv) {
    if (argc < 2) usage();
    Args a;
    a.command = argv[1];
    for (int i = 2; i < argc; ++i) {
        const std::string s = argv[i];
        auto value = [&]() -> std::string {
            if (i + 1 >= argc) usage();
            return argv[++i];
        };
        if (s == "--config") a.config = value();
        else if (s == "--cache") a.cache = value();
        else if (s == "--resources") a.resources = value();
        else if (s == "--encoder") a.encoder = value();
        else if (s == "--verifier") a.verifier = value();
        else if (s == "--set") a.set = value();
        else if (s == "--transcriber") a.transcriber = value();
        else if (s == "--segmenter") a.segmenter = value();
        else if (s == "--depth") a.depth = value();
        else if (s == "--events") a.events = true;
        else if (s == "--force") a.force = true;
        else if (s == "--no-verify") a.no_verify = true;
        else if (starts_with(s, "--")) usage();
        else a.positional.push_back(s);
    }
    return a;
}

EngineConfig load_config(const Args& a) {
    Json j = Json::object();
    if (!a.config.empty()) j = parse_json(read_text_file(path_from_utf8(a.config)), a.config);
    if (!a.cache.empty()) j["cache_dir"] = a.cache;
    if (!j.contains("cache_dir")) j["cache_dir"] = path_to_utf8(fs::temp_directory_path() / "emai-cache");
    if (!a.resources.empty()) j["resources_dir"] = a.resources;
    if (!a.encoder.empty()) j["models"]["frame_encoder"] = a.encoder;
    if (!a.verifier.empty()) j["models"]["verifier"] = a.verifier == "none" ? Json() : Json(a.verifier);
    if (!a.transcriber.empty()) j["models"]["transcriber"] = a.transcriber == "none" ? Json() : Json(a.transcriber);
    if (!a.segmenter.empty()) j["models"]["segmenter"] = a.segmenter == "none" ? Json() : Json(a.segmenter);
    if (!a.set.empty()) j.merge_patch(parse_json(a.set, "--set"));
    return EngineConfig::from_json(j);
}

// Run a job synchronously and return its terminal event.
enum class JobKind { Index, Query, Analyze, Search, Image };

Json run_job(Engine& engine, JobKind kind, const Json& request, bool print_events) {
    std::mutex m;
    std::condition_variable cv;
    std::optional<Json> terminal;
    auto sink = [&](const Json& e) {
        const std::string type = e.value("type", "");
        if (print_events) {
            std::lock_guard lock(m);
            std::cout << e.dump() << std::endl;
        } else if (type == "progress") {
            std::fprintf(stderr, "\r%-12s %5.1f%%", e.value("stage", "").c_str(), e.value("fraction", 0.0) * 100.0);
        } else if (type == "warning") {
            std::fprintf(stderr, "\nwarning: %s\n", e.value("message", "").c_str());
        }
        if (type == "done" || type == "error" || type == "cancelled") {
            std::lock_guard lock(m);
            terminal = e;
            cv.notify_all();
        }
    };
    switch (kind) {
        case JobKind::Index: engine.start_index(request, sink); break;
        case JobKind::Query: engine.start_query(request, sink); break;
        case JobKind::Analyze: engine.start_analyze(request, sink); break;
        case JobKind::Search: engine.start_search(request, sink); break;
        case JobKind::Image: engine.start_image(request, sink); break;
    }
    std::unique_lock lock(m);
    cv.wait(lock, [&] { return terminal.has_value(); });
    if (!print_events) std::fprintf(stderr, "\r%-24s\r", "");
    return *terminal;
}

int report_terminal(const Json& e) {
    if (e.value("type", "") == "error") {
        std::cerr << "error (" << e.value("code", "") << "): " << e.value("message", "") << "\n";
        return 1;
    }
    return 0;
}

std::string join(const Json& arr, std::string_view sep) {
    std::string out;
    for (const Json& v : arr) {
        if (!out.empty()) out += sep;
        out += v.is_string() ? v.get<std::string>() : v.dump();
    }
    return out;
}

void print_segments(const Json& result) {
    const Json segs = result.value("segments", Json::array());
    std::cout << "query: " << result.value("query", "") << "  (" << segs.size() << " segments, "
              << std::format("{:.2f}s", result.value("elapsed_sec", 0.0)) << ")\n";
    for (const Json& s : segs) {
        std::cout << std::format("  {} {} - {}  conf {:.2f}  {}", s.value("id", ""), format_timestamp(s.value("start", 0.0)),
                                 format_timestamp(s.value("end", 0.0)), s.value("confidence", 0.0), s.value("status", ""));
        if (s.contains("caption")) std::cout << "  \"" << s["caption"].get<std::string>() << "\"";
        std::cout << "\n";
    }
}

int cmd_eval(Engine& engine, const Args& a) {
    if (a.positional.empty()) usage();
    const fs::path ann_path = path_from_utf8(a.positional[0]);
    const Json ann = parse_json(read_text_file(ann_path), a.positional[0]);
    std::vector<QueryMetrics> metrics;
    Json per_query = Json::array();
    for (const Json& item : ann.value("items", Json::array())) {
        fs::path video = path_from_utf8(item.value("video", ""));
        if (video.is_relative()) video = ann_path.parent_path() / video;
        const std::string video_s = path_to_utf8(video);
        Json e = run_job(engine, JobKind::Index, Json{{"video", video_s}}, false);
        if (report_terminal(e)) return 1;
        e = run_job(engine, JobKind::Query, Json{{"video", video_s}, {"query", item.value("query", "")}, {"verify", !a.no_verify}},
                    false);
        if (report_terminal(e)) return 1;
        std::vector<PredictedSegment> pred;
        for (const Json& s : e["result"].value("segments", Json::array())) {
            if (s.value("status", "") == "rejected") continue;
            const double score = s.value("verifier_confidence", -1.0) >= 0 ? 1.0 + s["verifier_confidence"].get<double>()
                                                                          : s.value("confidence", 0.0);
            pred.push_back({s.value("start", 0.0), s.value("end", 0.0), score});
        }
        std::vector<Interval> truth;
        for (const Json& g : item.value("segments", Json::array())) truth.emplace_back(g[0].get<double>(), g[1].get<double>());
        const QueryMetrics m = evaluate_query(pred, truth, 0.5);
        metrics.push_back(m);
        per_query.push_back({{"video", item.value("video", "")}, {"query", item.value("query", "")},
                             {"top1_iou", m.top1_iou}, {"tp", m.true_positives}, {"predictions", m.predictions},
                             {"ground_truth", m.ground_truth}});
    }
    Json report = summarize(metrics, {0.3, 0.5, 0.7}, 0.5);
    report["per_query"] = per_query;
    std::cout << report.dump(2) << "\n";
    return 0;
}

void print_script(const Json& result) {
    const Json doc = result.value("analysis", Json::object());
    for (const Json& a : doc.value("annotations", Json::array())) {
        std::cout << std::format("{} - {}  {:<7} {}", format_timestamp(a.value("start", 0.0)),
                                 format_timestamp(a.value("end", 0.0)), a.value("kind", ""), a.value("text", ""));
        const Json kw = a.value("keywords", Json::array());
        if (a.value("kind", "") == "scene" && !kw.empty()) std::cout << "  [" << join(kw, ", ") << "]";
        std::cout << "\n";
    }
    std::cout << "counts: " << result.value("counts", Json::object()).dump() << "\n";
}

void print_hits(const Json& result) {
    const Json hits = result.value("hits", Json::array());
    std::cout << "search: " << result.value("query", "") << "  (" << hits.size() << " hits in "
              << result.value("videos_searched", 0) << " videos)\n";
    for (const Json& h : hits) {
        std::cout << std::format("  {:.2f}  {} - {}  {}  [{}]  {}\n", h.value("score", 0.0),
                                 format_timestamp(h.value("start", 0.0)), format_timestamp(h.value("end", 0.0)),
                                 path_to_utf8(path_from_utf8(h.value("video", "")).filename()),
                                 join(h.value("sources", Json::array()), ","), h.value("title", ""));
    }
}

}  // namespace

int main(int argc, char** argv) {
    const Args a = parse_args(argc, argv);
    try {
        if (a.command == "tokenize") {
            if (a.positional.size() < 2) usage();
            const ModelSpec spec = load_model_spec(Json(a.positional[0]), roles::kFrameEncoder);
            const auto registry = BackendRegistry::with_builtins();
            const auto tokenizer = registry.create_tokenizer(get_or<Json>(spec.params, "tokenizer", Json::object()), spec);
            const Json text_params = get_or<Json>(spec.params, "text", Json::object());
            const bool lowercase = get_or(text_params, "lowercase", true);
            const std::string text = lowercase ? unicode::lower_utf8(a.positional[1]) : a.positional[1];
            std::cout << Json(tokenizer->encode(text, get_or(text_params, "context_length", 77))).dump() << "\n";
            return 0;
        }
        if (a.command == "externalize") {
            // Moves a model's weights to a memory-mapped side file (what iOS does on load).
            if (a.positional.empty()) usage();
            std::string why;
            const bool done = externalize_onnx_weights(path_from_utf8(a.positional[0]), 1024, &why);
            std::cout << (done ? "externalized" : "unchanged: " + why) << "\n";
            return 0;
        }
        if (a.command == "validate-model") {
            if (a.positional.empty()) usage();
            Json cfg = Json{{"cache_dir", path_to_utf8(fs::temp_directory_path() / "emai-cache")}};
            Engine engine(EngineConfig::from_json(cfg));
            const Json report = engine.validate_model(path_from_utf8(a.positional[0]));
            std::cout << report.dump(2) << "\n";
            return report.value("ok", false) ? 0 : 1;
        }
        Engine engine(load_config(a));
        if (a.command == "backends") {
            std::cout << Json{{"version", Engine::version_info()}, {"backends", engine.list_backends()}}.dump(2) << "\n";
            return 0;
        }
        if (a.command == "probe") {
            if (a.positional.empty()) usage();
            std::cout << engine.probe(path_from_utf8(a.positional[0])).to_json().dump(2) << "\n";
            return 0;
        }
        if (a.command == "index") {
            if (a.positional.empty()) usage();
            const Json e = run_job(engine, JobKind::Index, Json{{"video", a.positional[0]}, {"force", a.force}}, a.events);
            if (!a.events && e.value("type", "") == "done") {
                Json r = e["result"];
                r.erase("thumbnails");
                std::cout << r.dump(2) << "\n";
            }
            return report_terminal(e);
        }
        if (a.command == "query") {
            if (a.positional.size() < 2) usage();
            const Json e = run_job(engine, JobKind::Query,
                                   Json{{"video", a.positional[0]}, {"query", a.positional[1]}, {"verify", !a.no_verify}},
                                   a.events);
            if (!a.events && e.value("type", "") == "done") print_segments(e["result"]);
            return report_terminal(e);
        }
        if (a.command == "analyze") {
            if (a.positional.empty()) usage();
            const Json e = run_job(engine, JobKind::Analyze, Json{{"video", a.positional[0]}, {"depth", a.depth}}, a.events);
            if (!a.events && e.value("type", "") == "done") print_script(e["result"]);
            return report_terminal(e);
        }
        if (a.command == "image") {
            if (a.positional.empty()) usage();
            Json req{{"image", a.positional[0]}, {"depth", a.depth}, {"force", a.force}};
            const Json e = run_job(engine, JobKind::Image, req, a.events);
            if (!a.events && e.value("type", "") == "done") {
                const Json& r = e["result"];
                std::cout << "image " << r["info"]["width"] << "x" << r["info"]["height"] << "  stages " << r["stages"].dump()
                          << "  " << r["elapsed_sec"].get<double>() << " s\n";
                for (const Json& an : r["analysis"]["annotations"]) {
                    const std::string kind = an.value("kind", "");
                    std::cout << "  " << kind << ": " << an.value("text", "");
                    if (kind == "object") {
                        std::cout << "  box " << an["data"]["box"].dump();
                        if (an["data"].contains("mask")) {
                            const ObjectMask m = ObjectMask::from_json(an["data"]["mask"]);
                            std::cout << std::format("  mask {:.1f}% (score {:.2f})", m.coverage() * 100, m.score);
                        }
                    } else if (kind == "tag" || kind == "safety") {
                        std::cout << std::format("  {:.2f}", an.value("confidence", 0.0));
                    }
                    std::cout << "\n";
                }
            }
            return report_terminal(e);
        }
        if (a.command == "search") {
            if (a.positional.empty()) usage();
            Json req{{"query", a.positional[0]}};
            if (a.positional.size() > 1) req["videos"] = std::vector<std::string>(a.positional.begin() + 1, a.positional.end());
            const Json e = run_job(engine, JobKind::Search, req, a.events);
            if (!a.events && e.value("type", "") == "done") print_hits(e["result"]);
            return report_terminal(e);
        }
        if (a.command == "eval") return cmd_eval(engine, a);
        usage();
    } catch (const Error& e) {
        std::cerr << "error (" << to_string(e.code()) << "): " << e.what() << "\n";
        return 1;
    } catch (const std::exception& e) {
        std::cerr << "error: " << e.what() << "\n";
        return 1;
    }
}
