#include "eval/metrics.h"

#include <algorithm>
#include <format>

#include "temporal/segments.h"

namespace emai {

QueryMetrics evaluate_query(const std::vector<PredictedSegment>& predicted, const std::vector<Interval>& truth,
                            double match_iou) {
    QueryMetrics m;
    m.predictions = static_cast<int>(predicted.size());
    m.ground_truth = static_cast<int>(truth.size());
    if (!predicted.empty() && !truth.empty()) {
        const auto top = std::max_element(predicted.begin(), predicted.end(),
                                          [](const auto& a, const auto& b) { return a.score < b.score; });
        for (const Interval& g : truth) m.top1_iou = std::max(m.top1_iou, temporal_iou(top->start, top->end, g.first, g.second));
    }
    // Greedy matching in descending score order.
    std::vector<size_t> order(predicted.size());
    for (size_t i = 0; i < order.size(); ++i) order[i] = i;
    std::sort(order.begin(), order.end(), [&](size_t a, size_t b) { return predicted[a].score > predicted[b].score; });
    std::vector<bool> used(truth.size(), false);
    for (size_t i : order) {
        double best = match_iou;
        int best_g = -1;
        for (size_t g = 0; g < truth.size(); ++g) {
            if (used[g]) continue;
            const double iou = temporal_iou(predicted[i].start, predicted[i].end, truth[g].first, truth[g].second);
            if (iou >= best) {
                best = iou;
                best_g = static_cast<int>(g);
            }
        }
        if (best_g >= 0) {
            used[static_cast<size_t>(best_g)] = true;
            ++m.true_positives;
        }
    }
    return m;
}

Json summarize(const std::vector<QueryMetrics>& per_query, const std::vector<double>& recall_thresholds,
               double match_iou) {
    const size_t n = per_query.size();
    double miou = 0;
    int tp = 0, preds = 0, gts = 0;
    Json recall = Json::object();
    for (double t : recall_thresholds) {
        int hits = 0;
        for (const auto& q : per_query) hits += q.top1_iou >= t ? 1 : 0;
        recall[std::format("R@1,IoU={:.1f}", t)] = n ? static_cast<double>(hits) / n : 0.0;
    }
    for (const auto& q : per_query) {
        miou += q.top1_iou;
        tp += q.true_positives;
        preds += q.predictions;
        gts += q.ground_truth;
    }
    const double precision = preds ? static_cast<double>(tp) / preds : 0.0;
    const double rec = gts ? static_cast<double>(tp) / gts : 0.0;
    const double f1 = precision + rec > 0 ? 2 * precision * rec / (precision + rec) : 0.0;
    return Json{{"queries", n},
                {"mIoU", n ? miou / n : 0.0},
                {"recall", recall},
                {"segment_match_iou", match_iou},
                {"precision", precision},
                {"recall_segments", rec},
                {"f1", f1}};
}

}  // namespace emai
