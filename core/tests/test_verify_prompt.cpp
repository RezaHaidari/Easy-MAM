#include <doctest/doctest.h>

#include "common/error.h"
#include "verify/verify_prompt.h"

using namespace emai;

namespace {
VerifyRequest request() {
    VerifyRequest r;
    r.query = "a red car";
    r.start_sec = 10.0;
    r.end_sec = 20.0;
    r.prompt_template = "Is {{query}} in {{start}}-{{end}} ({{start_sec}}..{{end_sec}})?";
    return r;
}
}  // namespace

TEST_CASE("prompt rendering fills every placeholder") {
    CHECK(render_verify_prompt(request()) == "Is a red car in 00:10.0-00:20.0 (10.0..20.0)?");
    CHECK(frame_label(65.0) == "Frame at 01:05.0 (65.0s):");
}

TEST_CASE("verifier answers are parsed tolerantly") {
    const auto r = parse_verify_response(
        R"(Sure! {"verdict": "partial", "start": 12.0, "end": 25.0, "confidence": 0.8, "caption": "A red car drives by."} )",
        request());
    CHECK(r.verdict == Verdict::Partial);
    CHECK(r.start_sec == 12.0);
    CHECK(r.end_sec == 20.0);  // clamped to the window
    CHECK(r.confidence == doctest::Approx(0.8));
    CHECK(r.caption == "A red car drives by.");

    const auto yes = parse_verify_response(R"({"verdict":"yes","start":0,"end":0,"confidence":2,"caption":""})", request());
    CHECK(yes.verdict == Verdict::Yes);
    CHECK(yes.start_sec == 10.0);  // non-partial answers keep the segment bounds
    CHECK(yes.end_sec == 20.0);
    CHECK(yes.confidence == 1.0f);

    CHECK(parse_verify_response(R"({"verdict":"no"})", request()).verdict == Verdict::No);
    CHECK_THROWS_AS(parse_verify_response("I think so", request()), Error);
    CHECK_THROWS_AS(parse_verify_response("{not json}", request()), Error);
}

TEST_CASE("grammar describes the JSON contract") {
    const std::string g = verify_json_grammar();
    CHECK(g.find("root ::=") == 0);
    CHECK(g.find("\\\"partial\\\"") != std::string::npos);
}
