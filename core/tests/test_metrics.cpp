#include <doctest/doctest.h>

#include "eval/metrics.h"
#include "shots/transnetv2_shot_detector.h"

using namespace emai;

TEST_CASE("query metrics: top-1 IoU and greedy matching") {
    const std::vector<PredictedSegment> pred{{0, 10, 0.9}, {20, 25, 0.5}, {40, 50, 0.2}};
    const std::vector<Interval> truth{{0, 8}, {21, 25}};
    const QueryMetrics m = evaluate_query(pred, truth, 0.5);
    CHECK(m.top1_iou == doctest::Approx(0.8));
    CHECK(m.true_positives == 2);
    CHECK(m.predictions == 3);
    const Json s = summarize({m}, {0.5, 0.9}, 0.5);
    CHECK(s["mIoU"].get<double>() == doctest::Approx(0.8));
    CHECK(s["recall"]["R@1,IoU=0.5"].get<double>() == 1.0);
    CHECK(s["recall"]["R@1,IoU=0.9"].get<double>() == 0.0);
    CHECK(s["precision"].get<double>() == doctest::Approx(2.0 / 3.0));
}

TEST_CASE("TransNetV2 predictions become cuts at the first frame after a transition") {
    std::vector<float> p(20, 0.0f);
    p[9] = 0.9f;             // hard cut: last frame of the old shot
    p[14] = p[15] = 0.8f;    // gradual transition
    std::vector<double> t(20);
    for (size_t i = 0; i < t.size(); ++i) t[i] = static_cast<double>(i) * 0.5;
    const auto cuts = TransNetV2ShotDetector::predictions_to_cuts(p, t, 0.5f, 0.5);
    CHECK(cuts == std::vector<double>{5.0, 8.0});
}
