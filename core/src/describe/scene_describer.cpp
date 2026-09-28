#include "describe/scene_describer.h"

#include <algorithm>
#include <format>
#include <set>

#include "common/error.h"
#include "common/strings.h"
#include "tokenize/unicode.h"

namespace emai {
namespace {

std::vector<std::string> string_list(const Json& j, const char* key, size_t max_items = 16) {
    std::vector<std::string> out;
    const auto it = j.find(key);
    if (it == j.end() || !it->is_array()) return out;
    for (const Json& v : *it) {
        if (!v.is_string()) continue;
        std::string s = trim(v.get<std::string>());
        if (s.empty() || s == "none" || s == "n/a") continue;
        if (std::find(out.begin(), out.end(), s) == out.end()) out.push_back(std::move(s));
        if (out.size() >= max_items) break;
    }
    return out;
}

std::string field(const Json& j, const char* key) {
    std::string s = trim(get_or<std::string>(j, key, ""));
    const std::string l = to_lower_ascii(s);
    return (l == "none" || l == "n/a" || l == "unknown") ? std::string() : s;
}

}  // namespace

const std::vector<std::string>& safety_labels() {
    static const std::vector<std::string> labels{"revealing_clothing", "nudity", "alcohol", "smoking",
                                                 "violence",           "weapon", "blood",   "drugs"};
    return labels;
}

std::string normalize_keyword(std::string_view s) {
    std::string lower = unicode::lower_utf8(s);
    std::string out;
    bool space = false;
    for (char c : lower) {
        if (c == ' ' || c == '\t' || c == '\n' || c == '_') {
            space = !out.empty();
            continue;
        }
        if (space) out.push_back(' ');
        space = false;
        out.push_back(c);
    }
    auto punct = [](char c) { return c == '.' || c == ',' || c == ';' || c == ':' || c == '!' || c == '?' || c == '"' || c == '\''; };
    while (!out.empty() && punct(out.back())) out.pop_back();
    size_t b = 0;
    while (b < out.size() && punct(out[b])) ++b;
    return out.substr(b);
}

Json SceneDescription::to_json() const {
    return Json{{"summary", summary}, {"setting", setting}, {"actions", actions}, {"people", people},
                {"animals", animals}, {"objects", objects}, {"text", text},     {"sport", sport},
                {"teams", teams},     {"score", score},     {"safety", safety}, {"tags", tags}};
}

SceneDescription SceneDescription::from_json(const Json& j) {
    SceneDescription d;
    d.summary = field(j, "summary");
    d.setting = field(j, "setting");
    d.actions = string_list(j, "actions");
    d.people = string_list(j, "people");
    d.animals = string_list(j, "animals");
    d.objects = string_list(j, "objects", 24);
    d.text = string_list(j, "text");
    d.sport = field(j, "sport");
    d.teams = string_list(j, "teams", 4);
    d.score = field(j, "score");
    for (const std::string& s : string_list(j, "safety")) {
        const std::string n = to_lower_ascii(s);
        if (std::find(safety_labels().begin(), safety_labels().end(), n) != safety_labels().end()) d.safety.push_back(n);
    }
    d.tags = string_list(j, "tags", 24);
    return d;
}

std::vector<std::string> SceneDescription::keywords() const {
    std::vector<std::string> out;
    std::set<std::string> seen;
    auto add = [&](const std::string& s) {
        const std::string k = normalize_keyword(s);
        if (!k.empty() && k.size() <= 80 && seen.insert(k).second) out.push_back(k);
    };
    for (const auto* list : {&actions, &people, &animals, &objects, &teams, &tags, &text}) {
        for (const std::string& s : *list) add(s);
    }
    if (!sport.empty()) add(sport);
    if (!setting.empty()) add(setting);
    if (!score.empty()) add(score);
    for (const std::string& s : safety) add(s);
    return out;
}

std::vector<DescribeOutcome> ISceneDescriber::describe_batch(const std::vector<DescribeRequest>& requests,
                                                             const CancelToken& cancel) {
    std::vector<DescribeOutcome> out;
    out.reserve(requests.size());
    for (const DescribeRequest& r : requests) {
        DescribeOutcome o;
        try {
            o.description = describe(r, cancel);
        } catch (const Cancelled&) {
            throw;
        } catch (const Error& e) {
            o.error = e.what();
        }
        out.push_back(std::move(o));
    }
    return out;
}

std::string render_describe_prompt(const DescribeRequest& r) {
    return render_template(r.prompt_template, {
                                                  {"start", format_timestamp(r.start_sec)},
                                                  {"end", format_timestamp(r.end_sec)},
                                                  {"start_sec", std::format("{:.1f}", r.start_sec)},
                                                  {"end_sec", std::format("{:.1f}", r.end_sec)},
                                                  {"frames", std::to_string(r.frames.size())},
                                              });
}

SceneDescription parse_scene_description(std::string_view text) {
    const size_t open = text.find('{');
    const size_t close = text.rfind('}');
    if (open == std::string_view::npos || close == std::string_view::npos || close < open) {
        throw Error(ErrorCode::Model, "describer returned no JSON object");
    }
    try {
        return SceneDescription::from_json(Json::parse(text.substr(open, close - open + 1)));
    } catch (const Json::exception& e) {
        throw Error(ErrorCode::Model, std::string("describer returned invalid JSON: ") + e.what());
    }
}

const char* describe_json_grammar() {
    return R"GBNF(root ::= "{" ws "\"summary\"" ws ":" ws long ws "," ws "\"setting\"" ws ":" ws str ws "," ws "\"actions\"" ws ":" ws arr ws "," ws "\"people\"" ws ":" ws arr ws "," ws "\"animals\"" ws ":" ws arr ws "," ws "\"objects\"" ws ":" ws arr ws "," ws "\"text\"" ws ":" ws arr ws "," ws "\"sport\"" ws ":" ws str ws "," ws "\"teams\"" ws ":" ws arr ws "," ws "\"score\"" ws ":" ws str ws "," ws "\"safety\"" ws ":" ws safety ws "," ws "\"tags\"" ws ":" ws arr ws "}"
arr ::= "[" ws ( str ( ws "," ws str ){0,11} )? ws "]"
safety ::= "[" ws ( flag ( ws "," ws flag ){0,5} )? ws "]"
flag ::= "\"revealing_clothing\"" | "\"nudity\"" | "\"alcohol\"" | "\"smoking\"" | "\"violence\"" | "\"weapon\"" | "\"blood\"" | "\"drugs\""
long ::= "\"" char{0,400} "\""
str ::= "\"" char{0,120} "\""
char ::= [^"\\\x7F\x00-\x1F] | "\\" ["\\/bfnrt]
ws ::= [ \t\n]{0,24}
)GBNF";
}

}  // namespace emai
