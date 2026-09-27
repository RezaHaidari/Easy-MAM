#include <doctest/doctest.h>

#include "common/error.h"
#include "scoring/concept_scorer.h"

using namespace emai;

namespace {
Matrix rows(std::initializer_list<std::vector<float>> r) {
    Matrix m;
    for (const auto& v : r) {
        m.cols = static_cast<int>(v.size());
        m.data.insert(m.data.end(), v.begin(), v.end());
        ++m.rows;
    }
    l2_normalize_rows(m);
    return m;
}
}  // namespace

TEST_CASE("prompt expansion supports alternatives and templates") {
    const auto p = expand_prompts("cycling | riding a bike", {"a photo of {}.", "{}"});
    CHECK(p == std::vector<std::string>{"a photo of cycling.", "cycling", "a photo of riding a bike.", "riding a bike"});
    CHECK_THROWS_AS(expand_prompts("  | ", {"{}"}), Error);
}

TEST_CASE("concept vector is the normalized mean") {
    const auto v = concept_vector(rows({{1, 0}, {0, 1}}));
    CHECK(v[0] == doctest::Approx(0.70710678));
    CHECK(v[1] == doctest::Approx(0.70710678));
}

TEST_CASE("sigmoid calibration uses the margin over background prompts") {
    const Matrix frames = rows({{1, 0, 0}, {0, 1, 0}});
    const std::vector<float> concept_vec{1, 0, 0};
    const Matrix bg = rows({{0, 1, 0}});
    Calibration cal;
    cal.type = Calibration::Type::Sigmoid;
    cal.slope = 10;
    cal.center = 0;
    const auto p = score_frames(frames, concept_vec, bg, cal);
    CHECK(p[0] > 0.99f);  // margin +1
    CHECK(p[1] < 0.01f);  // margin -1
}

TEST_CASE("softmax calibration compares against background prompts") {
    const Matrix frames = rows({{1, 0}, {0, 1}});
    const std::vector<float> concept_vec{1, 0};
    const Matrix bg = rows({{0, 1}});
    Calibration cal;
    cal.type = Calibration::Type::Softmax;
    cal.temperature = 0.1f;
    const auto p = score_frames(frames, concept_vec, bg, cal);
    CHECK(p[0] > 0.99f);
    CHECK(p[1] < 0.01f);
    cal.type = Calibration::Type::Raw;
    CHECK(score_frames(frames, concept_vec, Matrix(), cal)[0] == doctest::Approx(1.0));
}

TEST_CASE("calibration json round trip") {
    const Calibration c = Calibration::from_json(Json{{"type", "softmax"}, {"temperature", 0.02}});
    CHECK(c.type == Calibration::Type::Softmax);
    CHECK(c.temperature == doctest::Approx(0.02));
    CHECK_THROWS_AS(Calibration::from_json(Json{{"type", "magic"}}), Error);
}
