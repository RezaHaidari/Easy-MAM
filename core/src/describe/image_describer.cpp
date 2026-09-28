#include "describe/image_describer.h"

#include <algorithm>
#include <format>

#include "common/error.h"
#include "common/strings.h"

namespace emai {

std::string render_image_prompt(const ImageDescribeRequest& r, const std::string& tmpl) {
    return render_template(tmpl, {
                                     {"max_objects", std::to_string(r.max_objects)},
                                     {"width", std::to_string(r.image.image.width)},
                                     {"height", std::to_string(r.image.image.height)},
                                 });
}

std::string locate_objects_json_grammar(int max_objects) {
    return std::format(
        "root ::= \"[\" ws obj ( ws \",\" ws obj ){{0,{}}} ws \"]\"\n"
        "obj ::= \"{{\" ws \"\\\"bbox_2d\\\"\" ws \":\" ws box ws \",\" ws \"\\\"label\\\"\" ws \":\" ws str ws \"}}\"\n"
        "box ::= \"[\" ws num ws \",\" ws num ws \",\" ws num ws \",\" ws num ws \"]\"\n"
        "num ::= [0-9] | [1-9] [0-9] | [1-9] [0-9] [0-9] | \"1000\"\n"
        "str ::= \"\\\"\" char{{1,60}} \"\\\"\"\n"
        "char ::= [^\"\\\\\\x7F\\x00-\\x1F] | \"\\\\\" [\"\\\\/bfnrt]\n"
        "ws ::= [ \\t\\n]{{0,24}}\n",
        std::max(0, max_objects - 1));
}

std::vector<DetectedObject> parse_located_objects(std::string_view text, int max_objects) {
    const size_t open = text.find('[');
    const size_t close = text.rfind(']');
    if (open == std::string_view::npos || close == std::string_view::npos || close < open) {
        throw Error(ErrorCode::Model, "object locator returned no JSON list");
    }
    Json j;
    try {
        j = Json::parse(text.substr(open, close - open + 1));
    } catch (const Json::exception& e) {
        throw Error(ErrorCode::Model, std::string("object locator returned invalid JSON: ") + e.what());
    }
    std::vector<DetectedObject> out;
    for (const Json& o : j) {
        if (!o.is_object()) continue;
        const auto b = get_or<std::vector<double>>(o, "bbox_2d", {});
        const std::string label = trim(get_or<std::string>(o, "label", ""));
        if (b.size() != 4 || label.empty()) continue;
        auto norm = [](double v) { return static_cast<float>(std::clamp(v, 0.0, 1000.0) / 1000.0); };
        Box box{norm(std::min(b[0], b[2])), norm(std::min(b[1], b[3])), norm(std::max(b[0], b[2])),
                norm(std::max(b[1], b[3]))};
        if (box.x1 - box.x0 < 0.004f || box.y1 - box.y0 < 0.004f) continue;  // degenerate
        // The same region twice (often under another name): one object, the other name a keyword.
        const auto same = std::find_if(out.begin(), out.end(), [&](const DetectedObject& d) {
            return iou(d.box, box) > 0.85f || (to_lower_ascii(d.label) == to_lower_ascii(label) && iou(d.box, box) > 0.6f);
        });
        if (same != out.end()) {
            if (to_lower_ascii(same->label) != to_lower_ascii(label) &&
                std::find(same->keywords.begin(), same->keywords.end(), label) == same->keywords.end()) {
                same->keywords.push_back(label);
            }
            continue;
        }
        DetectedObject d;
        d.label = label;
        d.box = box;
        for (const std::string& k : get_or<std::vector<std::string>>(o, "keywords", {})) {
            const std::string t = trim(k);
            if (!t.empty()) d.keywords.push_back(t);
        }
        out.push_back(std::move(d));
        if (static_cast<int>(out.size()) >= max_objects) break;
    }
    return out;
}

}  // namespace emai
