#include "scoring/concept_scorer.h"

#include <algorithm>
#include <cmath>
#include <limits>

#include "common/error.h"
#include "common/strings.h"

namespace emai {

std::vector<std::string> expand_prompts(std::string_view query, const std::vector<std::string>& templates) {
    std::vector<std::string> phrasings;
    size_t pos = 0;
    while (pos <= query.size()) {
        const size_t bar = query.find('|', pos);
        const std::string part = trim(query.substr(pos, bar == std::string_view::npos ? std::string_view::npos : bar - pos));
        if (!part.empty()) phrasings.push_back(part);
        if (bar == std::string_view::npos) break;
        pos = bar + 1;
    }
    if (phrasings.empty()) throw Error(ErrorCode::InvalidArgument, "query is empty");

    std::vector<std::string> prompts;
    const std::vector<std::string> tmpl = templates.empty() ? std::vector<std::string>{"{}"} : templates;
    for (const std::string& p : phrasings) {
        for (const std::string& t : tmpl) prompts.push_back(apply_prompt_template(t, p));
    }
    return prompts;
}

std::vector<float> concept_vector(const Matrix& prompt_embeddings) {
    std::vector<float> v(static_cast<size_t>(prompt_embeddings.cols), 0.0f);
    for (int r = 0; r < prompt_embeddings.rows; ++r) {
        const auto row = prompt_embeddings.row(r);
        for (size_t c = 0; c < v.size(); ++c) v[c] += row[c];
    }
    l2_normalize(v);
    return v;
}

std::vector<float> score_frames(const Matrix& frames, std::span<const float> concept_vec, const Matrix& background,
                                const Calibration& cal) {
    std::vector<float> out(static_cast<size_t>(frames.rows));
    for (int i = 0; i < frames.rows; ++i) {
        const auto f = frames.row(i);
        const float sc = dot(f, concept_vec);
        float p = 0.0f;
        switch (cal.type) {
            case Calibration::Type::Sigmoid: {
                float best_bg = background.rows > 0 ? -std::numeric_limits<float>::infinity() : 0.0f;
                for (int b = 0; b < background.rows; ++b) best_bg = std::max(best_bg, dot(f, background.row(b)));
                const float margin = sc - best_bg;
                p = 1.0f / (1.0f + std::exp(-cal.slope * (margin - cal.center)));
                break;
            }
            case Calibration::Type::Softmax: {
                const float t = std::max(1e-6f, cal.temperature);
                float maxl = sc / t;
                for (int b = 0; b < background.rows; ++b) maxl = std::max(maxl, dot(f, background.row(b)) / t);
                double denom = std::exp(sc / t - maxl);
                const double num = denom;
                for (int b = 0; b < background.rows; ++b) denom += std::exp(dot(f, background.row(b)) / t - maxl);
                p = static_cast<float>(num / denom);
                break;
            }
            case Calibration::Type::Raw: p = std::clamp(sc, 0.0f, 1.0f); break;
        }
        out[static_cast<size_t>(i)] = p;
    }
    return out;
}

Calibration Calibration::from_json(const Json& j) {
    Calibration c;
    if (!j.is_object()) return c;
    const std::string type = get_or<std::string>(j, "type", "sigmoid");
    if (type == "sigmoid") {
        c.type = Type::Sigmoid;
    } else if (type == "softmax") {
        c.type = Type::Softmax;
    } else if (type == "raw") {
        c.type = Type::Raw;
    } else {
        throw Error(ErrorCode::InvalidArgument, "calibration.type must be sigmoid|softmax|raw, got '" + type + "'");
    }
    c.slope = get_or(j, "slope", c.slope);
    c.center = get_or(j, "center", c.center);
    c.temperature = get_or(j, "temperature", c.temperature);
    return c;
}

Json Calibration::to_json() const {
    const char* t = type == Type::Sigmoid ? "sigmoid" : type == Type::Softmax ? "softmax" : "raw";
    return Json{{"type", t}, {"slope", slope}, {"center", center}, {"temperature", temperature}};
}

}  // namespace emai
