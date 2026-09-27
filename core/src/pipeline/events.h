#pragma once

#include <functional>
#include <string>
#include <string_view>

#include "common/error.h"
#include "common/log.h"
#include "config/json_util.h"

namespace emai {

// Receives job events as JSON objects. Every job ends with exactly one terminal
// event: "done", "error" or "cancelled".
using EventSink = std::function<void(const Json&)>;

// A search result segment as reported to clients.
struct SegmentRecord {
    std::string id;
    double start = 0;
    double end = 0;
    float confidence = 0;  // embedding stage (smoothed probability)
    float peak = 0;
    std::string status = "candidate";  // candidate | verified | rejected
    std::string caption;
    float verifier_confidence = -1;  // < 0 when not verified
    bool refined = false;            // bounds tightened by the verifier

    Json to_json() const;
};

namespace events {
Json progress(std::string_view stage, double fraction, Json extra = Json::object());
Json error(ErrorCode code, std::string_view message);
Json cancelled();
Json done(Json result);
Json log(LogLevel level, std::string_view message);
}  // namespace events

}  // namespace emai
