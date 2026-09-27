#include "pipeline/events.h"

#include <algorithm>

namespace emai {

Json SegmentRecord::to_json() const {
    Json j{{"id", id},       {"start", start},   {"end", end},         {"confidence", confidence},
           {"peak", peak},   {"status", status}, {"refined", refined}};
    if (!caption.empty()) j["caption"] = caption;
    if (verifier_confidence >= 0) j["verifier_confidence"] = verifier_confidence;
    return j;
}

namespace events {

Json progress(std::string_view stage, double fraction, Json extra) {
    Json j{{"type", "progress"}, {"stage", stage}, {"fraction", std::clamp(fraction, 0.0, 1.0)}};
    if (extra.is_object()) j.update(extra);
    return j;
}

Json error(ErrorCode code, std::string_view message) {
    return Json{{"type", "error"}, {"code", to_string(code)}, {"message", message}};
}

Json cancelled() { return Json{{"type", "cancelled"}}; }

Json done(Json result) { return Json{{"type", "done"}, {"result", std::move(result)}}; }

Json log(LogLevel level, std::string_view message) {
    return Json{{"type", "log"}, {"level", std::string(to_string(level))}, {"message", std::string(message)}};
}

}  // namespace events
}  // namespace emai
