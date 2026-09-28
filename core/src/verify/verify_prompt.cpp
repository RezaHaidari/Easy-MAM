#include "verify/verify_prompt.h"

#include <algorithm>
#include <cmath>
#include <format>

#include "common/error.h"
#include "common/strings.h"
#include "config/json_util.h"

namespace emai {

std::string render_verify_prompt(const VerifyRequest& r) {
    return render_template(r.prompt_template, {
                                                  {"query", r.query},
                                                  {"start", format_timestamp(r.start_sec)},
                                                  {"end", format_timestamp(r.end_sec)},
                                                  {"start_sec", std::format("{:.1f}", r.start_sec)},
                                                  {"end_sec", std::format("{:.1f}", r.end_sec)},
                                              });
}

std::string frame_label(double time_sec) {
    return std::format("Frame at {} ({:.1f}s):", format_timestamp(time_sec), time_sec);
}

VerifyResult parse_verify_response(std::string_view text, const VerifyRequest& req) {
    const size_t open = text.find('{');
    const size_t close = text.rfind('}');
    if (open == std::string_view::npos || close == std::string_view::npos || close < open) {
        throw Error(ErrorCode::Model, "verifier returned no JSON object");
    }
    Json j;
    try {
        j = Json::parse(text.substr(open, close - open + 1));
    } catch (const Json::exception& e) {
        throw Error(ErrorCode::Model, std::string("verifier returned invalid JSON: ") + e.what());
    }

    VerifyResult out;
    const std::string verdict = to_lower_ascii(trim(get_or<std::string>(j, "verdict", "no")));
    if (verdict == "yes" || verdict == "true") {
        out.verdict = Verdict::Yes;
    } else if (verdict == "partial") {
        out.verdict = Verdict::Partial;
    } else {
        out.verdict = Verdict::No;
    }

    auto number = [&](const char* key, double fallback) {
        const auto it = j.find(key);
        if (it == j.end() || !it->is_number()) return fallback;
        const double v = it->get<double>();
        return std::isfinite(v) ? v : fallback;
    };
    out.start_sec = std::clamp(number("start", req.start_sec), req.start_sec, req.end_sec);
    out.end_sec = std::clamp(number("end", req.end_sec), req.start_sec, req.end_sec);
    if (out.verdict != Verdict::Partial || out.end_sec - out.start_sec < 0.5) {
        out.start_sec = req.start_sec;
        out.end_sec = req.end_sec;
    }
    out.confidence = static_cast<float>(std::clamp(number("confidence", 0.5), 0.0, 1.0));
    out.caption = trim(get_or<std::string>(j, "caption", ""));
    if (out.caption.size() > 300) out.caption.resize(300);
    return out;
}

const char* verify_json_grammar() {
    return R"GBNF(root ::= "{" ws "\"verdict\"" ws ":" ws verdict ws "," ws "\"start\"" ws ":" ws number ws "," ws "\"end\"" ws ":" ws number ws "," ws "\"confidence\"" ws ":" ws number ws "," ws "\"caption\"" ws ":" ws string ws "}"
verdict ::= "\"yes\"" | "\"partial\"" | "\"no\""
number ::= "-"? [0-9]{1,6} ("." [0-9]{1,3})?
string ::= "\"" char{0,240} "\""
char ::= [^"\\\x7F\x00-\x1F] | "\\" ["\\/bfnrt]
ws ::= [ \t\n]{0,24}
)GBNF";
}

std::string_view to_string(Verdict verdict) {
    switch (verdict) {
        case Verdict::Yes: return "yes";
        case Verdict::Partial: return "partial";
        case Verdict::No: return "no";
    }
    return "no";
}

}  // namespace emai
