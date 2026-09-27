#include <doctest/doctest.h>

#include "analysis/analysis_windows.h"
#include "analysis/annotations.h"
#include "analysis/bm25.h"
#include "analysis/vocabulary.h"
#include "common/error.h"
#include "describe/scene_describer.h"

using namespace emai;

TEST_CASE("search terms are lowercased, stemmed and stopword-free") {
    CHECK(search_terms("A horse is Running in the field") == std::vector<std::string>{"hors", "run", "field"});
    CHECK(search_terms("horses run") == std::vector<std::string>{"hors", "run"});
    CHECK(search_terms("revealing_clothing") == std::vector<std::string>{"reveal", "cloth"});
    CHECK(search_terms("Manchester United 2-1") == std::vector<std::string>{"manchester", "unit", "2", "1"});
    CHECK(stem("parties") == stem("party"));
    CHECK(stem("dancing") == stem("dance"));
    CHECK(stem("stopped") == stem("stop"));
    CHECK(stem("skateboarding") == stem("skateboard"));
    CHECK(stem("tennis") == "tennis");
}

TEST_CASE("BM25 ranks documents matching more and rarer terms first") {
    Bm25Index idx;
    idx.add(search_terms("a horse running across a field"));
    idx.add(search_terms("a man running on a track"));
    idx.add(search_terms("a dog sleeping"));
    idx.add(search_terms("a horse eating hay"));
    const auto hits = idx.search(search_terms("horse running"));
    REQUIRE(hits.size() == 3);
    CHECK(hits[0].doc == 0);
    CHECK(hits[0].matched_terms == 2);
    CHECK(hits[1].matched_terms == 1);
    CHECK(idx.search(search_terms("elephant")).empty());
    CHECK(Bm25Index().search({"x"}).empty());
}

TEST_CASE("analysis windows follow shots and depth limits") {
    const DepthOptions standard{true, 15.0, 1.0, 3};
    const std::vector<double> cuts{10.0, 20.0, 20.5};
    const auto w = plan_windows(40.0, cuts, standard);
    // 0-10, 10-20, 20-20.5 (merged into the previous), 20.5-40 split in two (19.5 s > 15 s)
    REQUIRE(w.size() == 4);
    CHECK(w[0].start == 0.0);
    CHECK(w[0].end == 10.0);
    CHECK(w[1].end == doctest::Approx(20.5));
    CHECK(w[2].end == doctest::Approx(30.25));
    CHECK(w[3].end == 40.0);

    const DepthOptions quick{false, 10.0, 1.0, 1};
    CHECK(plan_windows(25.0, cuts, quick).size() == 3);  // ignores cuts: 3 x 8.33 s
    CHECK(plan_windows(0.0, cuts, quick).empty());

    const auto t = spread_times(10.0, 16.0, 3);
    CHECK(t == std::vector<double>{11.0, 13.0, 15.0});
}

TEST_CASE("scene descriptions are parsed, cleaned and turned into keywords") {
    const SceneDescription d = parse_scene_description(R"(Here you go: {"summary": "Two teams play soccer.",
        "setting": "Stadium", "actions": ["player scoring a goal", "none"], "people": ["referee in black"],
        "animals": [], "objects": ["ball", "ball"], "text": ["MUN 2-1 LIV"], "sport": "soccer",
        "teams": ["Manchester United", "Liverpool"], "score": "2-1", "safety": ["alcohol", "made_up"], "tags": ["goal"]})");
    CHECK(d.summary == "Two teams play soccer.");
    CHECK(d.actions == std::vector<std::string>{"player scoring a goal"});
    CHECK(d.objects == std::vector<std::string>{"ball"});
    CHECK(d.safety == std::vector<std::string>{"alcohol"});  // unknown labels are dropped
    const auto kw = d.keywords();
    CHECK(std::find(kw.begin(), kw.end(), "manchester united") != kw.end());
    CHECK(std::find(kw.begin(), kw.end(), "stadium") != kw.end());
    CHECK(std::find(kw.begin(), kw.end(), "2-1") != kw.end());
    CHECK(SceneDescription::from_json(d.to_json()).to_json() == d.to_json());
    CHECK_THROWS_AS(parse_scene_description("no json here"), Error);
    CHECK(normalize_keyword("  Revealing_Clothing. ") == "revealing clothing");

    DescribeRequest r;
    r.start_sec = 5;
    r.end_sec = 65;
    r.frames.resize(2);
    r.prompt_template = "{{frames}} frames {{start}}-{{end}} ({{start_sec}}..{{end_sec}})";
    CHECK(render_describe_prompt(r) == "2 frames 00:05.0-01:05.0 (5.0..65.0)");
    CHECK(std::string(describe_json_grammar()).find("\"\\\"teams\\\"\"") != std::string::npos);
}

TEST_CASE("analysis documents round-trip and count keywords") {
    AnalysisDocument doc;
    doc.depth = "deep";
    doc.stages = {"scenes"};
    Annotation a;
    a.id = "scenes-1";
    a.kind = "scene";
    a.source = "scenes";
    a.start = 1;
    a.end = 4;
    a.text = "A horse runs.";
    a.keywords = {"horse", "field"};
    a.data = Json{{"summary", "A horse runs."}};
    doc.annotations.push_back(a);
    a.start = 0.5;
    a.keywords = {"horse"};
    doc.annotations.push_back(a);
    const auto counts = doc.keyword_counts();
    REQUIRE(counts.size() == 2);
    CHECK(counts[0].keyword == "horse");
    CHECK(counts[0].count == 2);
    CHECK(counts[0].first == 0.5);
    const AnalysisDocument back = AnalysisDocument::from_json(doc.to_json());
    CHECK(back.to_json() == doc.to_json());
}

TEST_CASE("the bundled vocabulary loads with safety entries") {
    const Vocabulary v = Vocabulary::load(fs::path(EMAI_REPO_DIR) / "config" / "vocabulary" / "tags.en.json");
    CHECK(v.entries.size() > 250);
    CHECK(v.templates.size() >= 1);
    const auto it = std::find_if(v.entries.begin(), v.entries.end(), [](const auto& e) { return e.safety == "alcohol"; });
    REQUIRE(it != v.entries.end());
    CHECK(!it->prompts.empty());
    CHECK(std::any_of(v.entries.begin(), v.entries.end(), [](const auto& e) { return e.name == "skateboarding"; }));
}
