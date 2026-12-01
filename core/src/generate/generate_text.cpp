#include "generate/generate_text.h"

#include <algorithm>
#include <format>
#include <utility>

#include "common/error.h"

namespace emai {

GenerateRequest parse_generate_request(const Json& r) {
    GenerateRequest g;
    g.prompt = get_or<std::string>(r, "prompt", "");
    if (g.prompt.empty()) throw Error(ErrorCode::InvalidArgument, "generate request needs 'prompt'");
    g.system = get_or<std::string>(r, "system", "");
    for (const Json& turn : get_or<Json>(r, "history", Json::array())) {
        const std::string role = get_or<std::string>(turn, "role", "");
        if (role != "user" && role != "assistant") {
            throw Error(ErrorCode::InvalidArgument, "history roles are 'user' or 'assistant'");
        }
        g.history.push_back({role, get_or<std::string>(turn, "content", "")});
    }
    g.max_tokens = std::clamp(get_or(r, "max_tokens", g.max_tokens), 1, 32768);
    g.temperature = get_or(r, "temperature", g.temperature);
    g.top_p = get_or(r, "top_p", g.top_p);
    g.top_k = get_or(r, "top_k", g.top_k);
    g.repeat_penalty = get_or(r, "repeat_penalty", g.repeat_penalty);
    g.seed = get_or<uint32_t>(r, "seed", g.seed);
    g.think = get_or(r, "think", g.think);
    g.image_max_side = get_or(r, "image_max_side", g.image_max_side);
    g.grammar = get_or<std::string>(r, "grammar", "");
    if (g.grammar.empty()) {
        if (const Json schema = get_or<Json>(r, "schema", Json()); schema.is_object()) {
            g.grammar = json_schema_grammar(schema);
        } else if (get_or(r, "json", false)) {
            g.grammar = json_any_grammar();
        }
    }
    return g;
}

const char* json_any_grammar() {
    return R"GBNF(root ::= object | array
value ::= object | array | string | number | "true" | "false" | "null"
object ::= "{" ws ( string ws ":" ws value ( ws "," ws string ws ":" ws value )* )? ws "}"
array ::= "[" ws ( value ( ws "," ws value )* )? ws "]"
string ::= "\"" char* "\""
char ::= [^"\\\x7F\x00-\x1F] | "\\" ( ["\\/bfnrt] | "u" [0-9a-fA-F]{4} )
number ::= "-"? ( "0" | [1-9] [0-9]{0,15} ) ( "." [0-9]{1,16} )? ( [eE] [-+]? [0-9]{1,3} )?
ws ::= [ \t\n]{0,20}
)GBNF";
}

namespace {

// A GBNF string literal matching `text` exactly.
std::string literal(std::string_view text) {
    std::string out = "\"";
    for (char c : text) {
        if (c == '"' || c == '\\') out += '\\';
        if (c == '\n') {
            out += "\\n";
            continue;
        }
        out += c;
    }
    return out + "\"";
}

class SchemaGrammar {
public:
    std::string build(const Json& schema) {
        const std::string root = rule_for(schema);
        std::string out = "root ::= " + root + "\n";
        for (const auto& r : rules_) out += r + "\n";
        out += R"GBNF(value ::= object | array | string | number | "true" | "false" | "null"
object ::= "{" ws ( string ws ":" ws value ( ws "," ws string ws ":" ws value )* )? ws "}"
array ::= "[" ws ( value ( ws "," ws value )* )? ws "]"
string ::= "\"" char* "\""
char ::= [^"\\\x7F\x00-\x1F] | "\\" ( ["\\/bfnrt] | "u" [0-9a-fA-F]{4} )
number ::= "-"? ( "0" | [1-9] [0-9]{0,15} ) ( "." [0-9]{1,16} )? ( [eE] [-+]? [0-9]{1,3} )?
integer ::= "-"? ( "0" | [1-9] [0-9]{0,15} )
boolean ::= "true" | "false"
ws ::= [ \t\n]{0,20}
)GBNF";
        return out;
    }

private:
    std::string add(const std::string& body) {
        const std::string name = std::format("r{}", rules_.size());
        rules_.push_back(name + " ::= " + body);
        return name;
    }

    std::string alternatives(const Json& list) {
        std::string body;
        for (const Json& s : list) body += (body.empty() ? "" : " | ") + rule_for(s);
        if (body.empty()) throw Error(ErrorCode::InvalidArgument, "schema: empty anyOf/oneOf/enum");
        return add(body);
    }

    std::string rule_for(const Json& s) {
        if (++depth_ > 32) throw Error(ErrorCode::InvalidArgument, "schema is nested too deeply");
        struct Leave {
            int& d;
            ~Leave() { --d; }
        } leave{depth_};
        if (s.is_boolean() || (s.is_object() && s.empty())) return "value";  // anything
        if (!s.is_object()) throw Error(ErrorCode::InvalidArgument, "schema: expected an object");
        if (s.contains("const")) return add(literal(s["const"].dump()));
        if (s.contains("enum")) {
            std::string body;
            for (const Json& v : s["enum"]) body += (body.empty() ? "" : " | ") + literal(v.dump());
            if (body.empty()) throw Error(ErrorCode::InvalidArgument, "schema: empty enum");
            return add(body);
        }
        for (const char* key : {"anyOf", "oneOf"}) {
            if (s.contains(key) && s[key].is_array()) return alternatives(s[key]);
        }
        const Json type = s.value("type", Json());
        if (type.is_array()) {
            Json list = Json::array();
            for (const Json& t : type) {
                Json one = s;
                one["type"] = t;
                list.push_back(one);
            }
            return alternatives(list);
        }
        const std::string t = type.is_string() ? type.get<std::string>()
                              : s.contains("properties")  ? "object"
                              : s.contains("items")       ? "array"
                                                          : "";
        if (t == "string") {
            const int max = s.value("maxLength", -1);
            const int min = std::max(0, s.value("minLength", 0));
            if (max < 0 && min == 0) return "string";
            return add(max < 0 ? std::format("\"\\\"\" char{{{},}} \"\\\"\"", min)
                               : std::format("\"\\\"\" char{{{},{}}} \"\\\"\"", min, std::max(min, max)));
        }
        if (t == "number") return "number";
        if (t == "integer") return "integer";
        if (t == "boolean") return "boolean";
        if (t == "null") return add("\"null\"");
        if (t == "array") {
            const std::string item = s.contains("items") ? rule_for(s["items"]) : "value";
            const int min = std::max(0, s.value("minItems", 0));
            const int max = s.value("maxItems", -1);
            if (max == 0) return add("\"[\" ws \"]\"");
            std::string list = item;
            if (max < 0) {
                list += std::format(" ( ws \",\" ws {} ){{{},}}", item, std::max(0, min - 1));
            } else if (std::max(min, max) > 1) {
                list += std::format(" ( ws \",\" ws {} ){{{},{}}}", item, std::max(0, min - 1), std::max(min, max) - 1);
            }
            return add(min > 0 ? std::format("\"[\" ws {} ws \"]\"", list)
                               : std::format("\"[\" ws ( {} )? ws \"]\"", list));
        }
        if (t == "object") {
            const Json props = s.value("properties", Json::object());
            if (!props.is_object() || props.empty()) return "object";
            std::string body = "\"{\" ws";
            bool first = true;
            for (const auto& [name, sub] : props.items()) {
                if (!first) body += " \",\" ws";
                first = false;
                body += " " + literal(Json(name).dump()) + " ws \":\" ws " + rule_for(sub) + " ws";
            }
            return add(body + " \"}\"");
        }
        if (t.empty()) return "value";
        throw Error(ErrorCode::InvalidArgument, "schema: unsupported type '" + t + "'");
    }

    std::vector<std::string> rules_;
    int depth_ = 0;
};

// Length of the UTF-8 sequence a lead byte starts (1 for anything invalid, so it passes on).
size_t sequence_length(unsigned char c) {
    if (c >= 0xF0 && c <= 0xF7) return 4;
    if (c >= 0xE0) return c <= 0xEF ? 3 : 1;
    if (c >= 0xC0) return 2;
    return 1;
}

std::string_view ltrim(std::string_view s) {
    while (!s.empty() && (s.front() == ' ' || s.front() == '\n' || s.front() == '\r' || s.front() == '\t')) {
        s.remove_prefix(1);
    }
    return s;
}

constexpr std::string_view kOpen = "<think>";
constexpr std::string_view kClose = "</think>";

}  // namespace

std::string json_schema_grammar(const Json& schema) { return SchemaGrammar().build(schema); }

std::string Utf8Joiner::feed(std::string_view bytes) {
    pending_.append(bytes);
    // Find where the last (possibly incomplete) sequence starts: at most 3 bytes back.
    size_t cut = pending_.size();
    for (size_t back = 1; back <= std::min<size_t>(4, pending_.size()); ++back) {
        const auto c = static_cast<unsigned char>(pending_[pending_.size() - back]);
        if ((c & 0xC0) == 0x80) continue;  // continuation byte
        if (sequence_length(c) > back) cut = pending_.size() - back;
        break;
    }
    std::string out = pending_.substr(0, cut);
    pending_.erase(0, cut);
    return out;
}

std::string Utf8Joiner::flush() { return std::exchange(pending_, std::string()); }

std::string ReasoningFilter::feed(std::string_view text) {
    if (state_ == State::Pass) return std::string(text);
    buffer_.append(text);
    if (state_ == State::Start) {
        const std::string_view head = ltrim(buffer_);
        if (head.empty()) return {};
        if (head.size() < kOpen.size() && kOpen.starts_with(head)) return {};  // maybe "<think>"
        if (!head.starts_with(kOpen)) {
            state_ = State::Pass;
            std::string out(head);
            buffer_.clear();
            return out;
        }
        buffer_ = std::string(head.substr(kOpen.size()));
        state_ = State::Inside;
    }
    if (state_ == State::Inside) {
        const size_t end = buffer_.find(kClose);
        if (end == std::string::npos) {
            // Keep only what could be the start of the closing tag.
            if (buffer_.size() > kClose.size()) buffer_.erase(0, buffer_.size() - kClose.size());
            return {};
        }
        buffer_.erase(0, end + kClose.size());
        state_ = State::After;
    }
    // After the reasoning: skip the blank lines before the answer.
    const std::string_view rest = ltrim(buffer_);
    if (rest.empty()) {
        buffer_.clear();
        return {};
    }
    state_ = State::Pass;
    std::string out(rest);
    buffer_.clear();
    return out;
}

std::string ReasoningFilter::flush() {
    std::string out = state_ == State::Start ? std::string(ltrim(buffer_)) : std::string();
    buffer_.clear();
    return out;
}

}  // namespace emai
