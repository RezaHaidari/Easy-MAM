#pragma once

#include <utility>
#include <vector>

#include "config/json_util.h"

namespace emai {

using Interval = std::pair<double, double>;

struct PredictedSegment {
    double start = 0;
    double end = 0;
    double score = 0;  // ranking score (higher = more confident)
};

// Metrics for one query: top-1 IoU (Charades-STA style) plus segment-level
// precision/recall at an IoU threshold with greedy one-to-one matching.
struct QueryMetrics {
    double top1_iou = 0;
    int true_positives = 0;
    int predictions = 0;
    int ground_truth = 0;
};

QueryMetrics evaluate_query(const std::vector<PredictedSegment>& predicted, const std::vector<Interval>& truth,
                            double match_iou);

// Aggregate: mIoU, R@1 at each IoU threshold, precision/recall/F1 at match_iou.
Json summarize(const std::vector<QueryMetrics>& per_query, const std::vector<double>& recall_thresholds,
               double match_iou);

}  // namespace emai
