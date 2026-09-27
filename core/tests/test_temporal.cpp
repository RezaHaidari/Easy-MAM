#include <doctest/doctest.h>

#include "temporal/segments.h"
#include "temporal/smoothing.h"

using namespace emai;

namespace {
std::vector<double> times_at(size_t n, double fps = 1.0) {
    std::vector<double> t(n);
    for (size_t i = 0; i < n; ++i) t[i] = static_cast<double>(i) / fps;
    return t;
}
}  // namespace

TEST_CASE("window sizes are odd") {
    CHECK(window_frames(3.0, 1.0) == 3);
    CHECK(window_frames(4.0, 1.0) == 5);
    CHECK(window_frames(0.1, 1.0) == 1);
    CHECK(window_frames(3.0, 2.0) == 7);
}

TEST_CASE("median filter removes single-sample spikes") {
    const std::vector<float> x{0, 0, 1, 0, 0, 1, 1, 1, 0, 1, 1};
    const auto m = median_filter(x, 3);
    CHECK(m[2] == 0.0f);
    CHECK(m[8] == 1.0f);
    CHECK(m.size() == x.size());
    const auto a = mean_filter(std::vector<float>{0, 3, 0}, 3);
    CHECK(a[1] == doctest::Approx(1.0));
    CHECK(a[0] == doctest::Approx(0.0));  // edge window shrinks to 1
}

TEST_CASE("hysteresis keeps weak neighbours of strong peaks only") {
    const std::vector<float> p{0.1f, 0.5f, 0.9f, 0.5f, 0.1f, 0.5f, 0.5f, 0.1f};
    const auto m = hysteresis_mask(p, 0.8f, 0.4f);
    CHECK(m == std::vector<uint8_t>{0, 1, 1, 1, 0, 0, 0, 0});
}

TEST_CASE("viterbi bridges short dips and ignores short blips") {
    std::vector<float> p(30, 0.1f);
    for (int i = 5; i < 20; ++i) p[static_cast<size_t>(i)] = 0.9f;
    p[12] = 0.3f;   // dip inside a segment
    p[25] = 0.7f;   // isolated blip
    const auto m = viterbi_mask(p, 0.5f, 4.0f);
    for (int i = 5; i < 20; ++i) CHECK(m[static_cast<size_t>(i)] == 1);
    CHECK(m[25] == 0);
    CHECK(m[2] == 0);
    // Without a switching penalty Viterbi equals thresholding.
    CHECK(viterbi_mask(p, 0.5f, 0.0f) == threshold_mask(p, 0.5f));
}

TEST_CASE("mask to segments uses sample spacing and clamps to duration") {
    const std::vector<uint8_t> mask{0, 1, 1, 0, 1};
    const auto segs = mask_to_segments(mask, times_at(5), 4.5);
    REQUIRE(segs.size() == 2);
    CHECK(segs[0].start == 1.0);
    CHECK(segs[0].end == 3.0);
    CHECK(segs[1].start == 4.0);
    CHECK(segs[1].end == 4.5);
}

TEST_CASE("merge, drop and snap") {
    std::vector<Segment> segs{{0, 2}, {3, 5}, {10, 11}};
    auto merged = merge_gaps(segs, 1.5);
    REQUIRE(merged.size() == 2);
    CHECK(merged[0].end == 5.0);
    auto kept = drop_short(merged, 2.0);
    REQUIRE(kept.size() == 1);
    const std::vector<double> cuts{4.2, 9.5};
    auto snapped = snap_to_cuts({{9.8, 12.9}}, cuts, 13.5, 1.0);
    REQUIRE(snapped.size() == 1);
    CHECK(snapped[0].start == 9.5);
    CHECK(snapped[0].end == 13.5);  // video end is also an anchor
    auto untouched = snap_to_cuts({{6.0, 7.0}}, cuts, 20.0, 1.0);
    CHECK(untouched[0].start == 6.0);
}

TEST_CASE("full segmentation chain on a clean signal") {
    std::vector<float> p(60, 0.05f);
    for (int i = 10; i < 30; ++i) p[static_cast<size_t>(i)] = 0.95f;
    for (int i = 32; i < 40; ++i) p[static_cast<size_t>(i)] = 0.95f;  // 2 s gap -> merged
    SmoothingOptions sm;
    SegmentOptions so;
    const std::vector<double> cuts{10.0, 40.0};
    const auto r = segment_scores(p, times_at(60), 60.0, 1.0, cuts, sm, so);
    REQUIRE(r.segments.size() == 1);
    CHECK(r.segments[0].start == doctest::Approx(10.0));
    CHECK(r.segments[0].end == doctest::Approx(40.0));
    CHECK(r.segments[0].confidence > 0.7f);
    CHECK(temporal_iou(0, 10, 5, 15) == doctest::Approx(1.0 / 3.0));
}
