// Still images: decoding (EXIF orientation), masks (RLE), the model's answer format,
// and the image job end to end with a scripted vision-language model and a fake SAM.

#include <doctest/doctest.h>

#include <condition_variable>
#include <mutex>
#include <optional>

#include "common/fs.h"
#include "decode/image_decode.h"
#include "describe/image_describer.h"
#include "engine/engine.h"
#include "registry/registry.h"
#include "segment/segmenter.h"

using namespace emai;

namespace {

const fs::path kFixtures = EMAI_FIXTURES_DIR;

bool image_fixtures() {
    return fs::exists(kFixtures / "shapes.png") && fs::exists(kFixtures / "models" / "fake-sam" / "model.json");
}

// Finds the red square and the green rectangle of shapes.png (320x240), like a VLM would.
class ScriptedImageVlm final : public IVerifier, public IImageDescriber {
public:
    std::string id() const override { return "scripted-image-vlm"; }
    VerifyResult verify(const VerifyRequest&, const CancelToken&) override { return {}; }
    IImageDescriber* image_describer() override { return this; }
    bool reports_safety() const override { return safety; }
    ImageDescription describe_image(const ImageDescribeRequest& r, const CancelToken&) override {
        ++calls;
        with_objects = r.with_objects;
        side = std::max(r.image.image.width, r.image.image.height);
        ImageDescription d;
        d.scene.summary = "A red square and a green rectangle on a white background.";
        d.scene.objects = {"red square", "green rectangle"};
        d.scene.tags = {"shapes", "geometry"};
        d.scene.safety = flags;
        if (r.with_objects) {
            d.objects.push_back({"red square", {"square", "red"}, Box{40 / 320.f, 40 / 240.f, 140 / 320.f, 140 / 240.f}});
            d.objects.push_back({"green rectangle", {"rectangle"}, Box{180 / 320.f, 100 / 240.f, 290 / 320.f, 210 / 240.f}});
        }
        return d;
    }
    bool safety = true;               // reports_safety()
    std::vector<std::string> flags;   // safety flags in the description
    int calls = 0;
    bool with_objects = false;
    int side = 0;
};

struct ImageFixture {
    std::shared_ptr<ScriptedImageVlm> vlm = std::make_shared<ScriptedImageVlm>();
    fs::path cache;
    std::unique_ptr<Engine> engine;

    explicit ImageFixture(const std::string& name, bool with_segmenter = true, bool with_vlm = true) {
        cache = fs::temp_directory_path() / name;
        fs::remove_all(cache);
        fs::create_directories(cache);
        BackendRegistry registry = BackendRegistry::with_builtins();
        registry.add_verifier("scripted", "test", [this](const ModelSpec&, const RuntimeOptions&) { return vlm; });
        Json models{{"frame_encoder", path_to_utf8(kFixtures / "models" / "fake-clip")}};
        if (with_vlm) models["verifier"] = {{"id", "scripted-image-vlm"}, {"role", "verifier"}, {"backend", "scripted"}};
        if (with_segmenter) models["segmenter"] = path_to_utf8(kFixtures / "models" / "fake-sam");
        const Json config{{"cache_dir", path_to_utf8(cache)},
                          {"resources_dir", path_to_utf8(fs::path(EMAI_REPO_DIR) / "config")},
                          {"log_level", "warn"},
                          {"models", models}};
        engine = std::make_unique<Engine>(EngineConfig::from_json(config), std::move(registry));
    }

    Json run(const std::string& kind, const Json& request, std::vector<Json>* all = nullptr) {
        std::mutex m;
        std::condition_variable cv;
        std::optional<Json> terminal;
        auto sink = [&](const Json& e) {
            std::lock_guard lock(m);
            if (all) all->push_back(e);
            const std::string t = e.value("type", "");
            if (t == "done" || t == "error" || t == "cancelled") {
                terminal = e;
                cv.notify_all();
            }
        };
        if (kind == "image") engine->start_image(request, sink);
        else engine->start_search(request, sink);
        std::unique_lock lock(m);
        cv.wait(lock, [&] { return terminal.has_value(); });
        return *terminal;
    }
};

std::vector<Json> of_kind(const Json& doc, const std::string& kind) {
    std::vector<Json> out;
    for (const Json& a : doc["annotations"]) {
        if (a["kind"] == kind) out.push_back(a);
    }
    return out;
}

}  // namespace

TEST_CASE("run-length masks round-trip and measure coverage") {
    const std::vector<uint8_t> bits{0, 0, 1, 1, 1, 0, 1, 0, 0, 0};
    const auto rle = rle_encode(bits);
    CHECK(rle == std::vector<uint32_t>{2, 3, 1, 1, 3});
    CHECK(rle_decode(rle, bits.size()) == bits);
    CHECK(rle_encode({1, 1}) == std::vector<uint32_t>{0, 2});  // starts with a (zero-length) run of 0s
    ObjectMask m;
    m.width = 5;
    m.height = 2;
    m.rle = rle;
    CHECK(m.coverage() == doctest::Approx(0.4));
    CHECK(ObjectMask::from_json(m.to_json()).rle == rle);
    CHECK(iou(Box{0, 0, 0.5f, 0.5f}, Box{0, 0, 0.5f, 0.5f}) == doctest::Approx(1.0));
    CHECK(iou(Box{0, 0, 0.5f, 0.5f}, Box{0.5f, 0.5f, 1, 1}) == doctest::Approx(0.0));
}

TEST_CASE("object answers cut off by the token limit keep their complete entries") {
    const std::string cut =
        R"([{"bbox_2d": [10, 10, 200, 200], "label": "apple", "keywords": ["fruit"]},)"
        R"( {"bbox_2d": [300, 300, 500, 500], "label": "tree \"big\"", "keywords": []},)"
        R"( {"bbox_2d": [600, 6)";
    const auto objects = parse_located_objects(cut, 40);
    REQUIRE(objects.size() == 2);
    CHECK(objects[0].label == "apple");
    CHECK(objects[1].label == "tree \"big\"");
    CHECK(parse_located_objects(R"([{"bbox_2d": [1, 2)", 40).empty());
}

TEST_CASE("object answers: boxes are normalized, clamped, de-duplicated") {
    const std::string answer = R"([
        {"bbox_2d": [100, 200, 400, 600], "label": "red car", "keywords": ["sedan"]},
        {"bbox_2d": [102, 201, 401, 598], "label": "Red car"},
        {"bbox_2d": [900, 900, 800, 1200], "label": "blue car"},
        {"bbox_2d": [10, 10, 11, 11], "label": "speck"}])";
    const auto objects = parse_located_objects(answer, 40);
    REQUIRE(objects.size() == 2);  // duplicate merged, degenerate dropped
    CHECK(objects[0].box.x0 == doctest::Approx(0.1));
    CHECK(objects[0].box.y1 == doctest::Approx(0.6));
    CHECK(objects[0].keywords == std::vector<std::string>{"sedan"});
    CHECK(objects[1].label == "blue car");
    CHECK(objects[1].box.x0 == doctest::Approx(0.8));  // corners reordered
    CHECK(objects[1].box.y1 == doctest::Approx(1.0));  // clamped
    CHECK(parse_located_objects(answer, 1).size() == 1);
    CHECK_THROWS(parse_located_objects("no list here", 5));

    const std::string g = locate_objects_json_grammar(10);
    CHECK(g.find("root ::= \"[\"") == 0);
    CHECK(g.find("{0,9}") != std::string::npos);
    CHECK(g.find("\\\"bbox_2d\\\"") != std::string::npos);
}

TEST_SUITE("integration") {
    TEST_CASE("images decode upright (EXIF orientation)") {
        if (!image_fixtures()) return;
        VideoInfo info;
        const BackendRegistry registry = BackendRegistry::with_builtins();
        const ImageRGB8 img = decode_image(registry, IndexingOptions{}, kFixtures / "rotated.jpg", 1024, info);
        CHECK(exif_orientation(kFixtures / "rotated.jpg") == 6);
        CHECK(info.is_image);
        CHECK(img.width == 32);
        CHECK(img.height == 64);
        CHECK(info.width == 32);
        const uint8_t* top = img.at(16, 8);
        const uint8_t* bottom = img.at(16, 56);
        CHECK(top[0] > 200);    // red on top
        CHECK(top[2] < 80);
        CHECK(bottom[2] > 200);  // blue below
        CHECK(exif_orientation(kFixtures / "shapes.png") == 1);
    }

    TEST_CASE("still images give their one frame at any requested time (posters)") {
        if (!image_fixtures()) return;
        const BackendRegistry registry = BackendRegistry::with_builtins();
        for (const char* name : {"rotated.jpg", "shapes.png"}) {
            CAPTURE(name);
            auto source = registry.create_frame_source(IndexingOptions{});
            const VideoInfo info = source->open(kFixtures / name);
            CHECK(info.is_image);
            CHECK(info.duration_sec == 0.0);
            CancelToken never;
            // A poster asks for 10% into the "video"; a later request goes back to the start.
            CHECK(source->grab({0.004}, 320, never).size() == 1);
            CHECK(source->grab({0.0, 2.0}, 320, never).size() == 2);
        }
    }

    TEST_CASE("the image job tags, describes, locates and masks objects; search finds them") {
        if (!image_fixtures()) return;
        ImageFixture f("emai-it-image");
        const std::string image = path_to_utf8(kFixtures / "shapes.png");
        std::vector<Json> events;
        const Json done = f.run("image", Json{{"image", image}, {"depth", "standard"}}, &events);
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        const Json& result = done["result"];
        CHECK(result["info"]["is_image"] == true);
        CHECK(result["info"]["width"] == 320);
        CHECK(result["stages"] == Json{"embed", "describe", "masks"});  // tags only stand in for a description
        CHECK(f.vlm->with_objects);
        CHECK(f.vlm->side == 320);  // sent whole (below image_max_side)

        const Json& doc = result["analysis"];
        const auto scenes = of_kind(doc, "scene");
        REQUIRE(scenes.size() == 1);
        CHECK(scenes[0]["text"] == "A red square and a green rectangle on a white background.");
        const auto objects = of_kind(doc, "object");
        REQUIRE(objects.size() == 2);
        CHECK(objects[0]["label"] == "red square");
        CHECK(objects[0]["keywords"] == Json{"red square", "square", "red"});

        // The fake SAM returns the box region: the mask covers the red square and nothing else.
        const ObjectMask mask = ObjectMask::from_json(objects[0]["data"]["mask"]);
        CHECK(mask.width == 320);
        CHECK(mask.height == 240);
        CHECK(mask.coverage() == doctest::Approx(100.0 * 100.0 / (320 * 240)).epsilon(0.05));
        const auto bits = rle_decode(mask.rle, static_cast<size_t>(mask.width) * mask.height);
        CHECK(bits[90 * 320 + 90] == 1);    // inside the square
        CHECK(bits[200 * 320 + 250] == 0);  // inside the green rectangle
        CHECK(objects[0]["data"]["box"].size() == 4);

        CHECK(std::count_if(events.begin(), events.end(), [](const Json& e) { return e["type"] == "annotation"; }) ==
              static_cast<long>(doc["annotations"].size()));

        // Library search finds the image by an object's label and points at that object.
        const Json found = f.run("search", Json{{"query", "red square"}, {"videos", {image}}});
        REQUIRE(found["type"] == "done");
        const Json& hits = found["result"]["hits"];
        REQUIRE(!hits.empty());
        CHECK(hits[0]["media"] == "image");
        bool points_at_object = false;
        for (const Json& m : hits[0]["matches"]) points_at_object |= m["annotation"] == objects[0]["id"];
        CHECK(points_at_object);

        // With its key, the same image is found without the file (e.g. a Photos asset), and
        // the hit names the path the caller gave.
        const std::string key = result["fingerprint"];
        const Json keyed = f.run("search", Json{{"query", "red square"},
                                                {"videos", Json::array({{{"path", "photos://A1"}, {"key", key}}})}});
        REQUIRE(keyed["type"] == "done");
        REQUIRE(!keyed["result"]["hits"].empty());
        CHECK(keyed["result"]["hits"][0]["video"] == "photos://A1");
        CHECK(keyed["result"]["hits"][0]["key"] == key);

        // Everything cached, nothing listed: hits carry their keys (the caller maps them).
        const Json everything = f.run("search", Json{{"query", "red square"}, {"all", true}});
        REQUIRE(everything["type"] == "done");
        REQUIRE(!everything["result"]["hits"].empty());
        CHECK(everything["result"]["hits"][0]["key"] == key);
        CHECK(everything["result"]["hits"][0]["media"] == "image");
        // Only the visual part (the app searches the text itself).
        const Json visual = f.run("search", Json{{"query", "red square"}, {"all", true}, {"lexical", false}});
        REQUIRE(visual["type"] == "done");
        CHECK(visual["result"]["annotations_searched"] == 0);
        for (const Json& h : visual["result"]["hits"]) CHECK(h["sources"] == Json{"visual"});
    }

    TEST_CASE("without a vision-language model, vocabulary tags stand in for the description") {
        if (!image_fixtures()) return;
        ImageFixture f("emai-it-image-tags", /*with_segmenter=*/false, /*with_vlm=*/false);
        const Json done = f.run("image", Json{{"image", path_to_utf8(kFixtures / "shapes.png")}});
        REQUIRE_MESSAGE(done["type"] == "done", done.dump());
        CHECK(done["result"]["stages"] == Json{"embed", "tags"});
        CHECK(of_kind(done["result"]["analysis"], "scene").empty());
    }

    TEST_CASE("a model whose safety flags are not trusted: the vocabulary scan reports safety instead") {
        if (!image_fixtures()) return;
        const std::string image = path_to_utf8(kFixtures / "shapes.png");
        ImageFixture trusted("emai-it-image-safety", /*with_segmenter=*/false);
        trusted.vlm->flags = {"blood"};
        const Json t = trusted.run("image", Json{{"image", image}});
        REQUIRE(t["type"] == "done");
        const auto flags = of_kind(t["result"]["analysis"], "safety");
        REQUIRE(flags.size() == 1);
        CHECK(flags[0]["label"] == "blood");
        CHECK(flags[0]["source"] == "describe");

        ImageFixture small("emai-it-image-no-safety", /*with_segmenter=*/false);
        small.vlm->flags = {"blood"};
        small.vlm->safety = false;
        const Json s = small.run("image", Json{{"image", image}});
        REQUIRE(s["type"] == "done");
        CHECK(s["result"]["stages"] == Json{"embed", "describe", "tags"});
        const Json& doc = s["result"]["analysis"];
        CHECK(of_kind(doc, "scene").size() == 1);
        for (const Json& a : doc["annotations"]) {
            const bool model_flag = a["source"] == "describe" && a["kind"] == "safety";
            const bool scan_tag = a["source"] == "tags" && a["kind"] != "safety";
            CHECK_FALSE(model_flag);  // the model's flags are dropped
            CHECK_FALSE(scan_tag);    // the scan adds safety only
        }
    }

    TEST_CASE("quick depth skips objects; no segmenter keeps boxes without masks") {
        if (!image_fixtures()) return;
        ImageFixture quick("emai-it-image-quick");
        const std::string image = path_to_utf8(kFixtures / "shapes.png");
        const Json q = quick.run("image", Json{{"image", image}, {"depth", "quick"}});
        REQUIRE(q["type"] == "done");
        CHECK_FALSE(quick.vlm->with_objects);
        CHECK(of_kind(q["result"]["analysis"], "object").empty());

        ImageFixture boxes("emai-it-image-boxes", /*with_segmenter=*/false);
        std::vector<Json> events;
        const Json b = boxes.run("image", Json{{"image", image}}, &events);
        REQUIRE(b["type"] == "done");
        const auto objects = of_kind(b["result"]["analysis"], "object");
        REQUIRE(objects.size() == 2);
        CHECK(objects[0]["data"].contains("box"));
        CHECK_FALSE(objects[0]["data"].contains("mask"));
        CHECK(std::any_of(events.begin(), events.end(), [](const Json& e) {
            return e["type"] == "warning" && e["message"].get<std::string>().find("segmenter") != std::string::npos;
        }));
    }
}
