#include "common/strings.h"

#include <cctype>
#include <cmath>
#include <format>

namespace emai {

std::string trim(std::string_view s) {
    size_t b = 0, e = s.size();
    while (b < e && std::isspace(static_cast<unsigned char>(s[b]))) ++b;
    while (e > b && std::isspace(static_cast<unsigned char>(s[e - 1]))) --e;
    return std::string(s.substr(b, e - b));
}

std::string to_lower_ascii(std::string_view s) {
    std::string out(s);
    for (char& c : out) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return out;
}

bool starts_with(std::string_view s, std::string_view prefix) { return s.substr(0, prefix.size()) == prefix; }

std::string apply_prompt_template(std::string_view tmpl, std::string_view value) {
    std::string out;
    size_t pos = 0;
    bool replaced = false;
    while (true) {
        const size_t hit = tmpl.find("{}", pos);
        if (hit == std::string_view::npos) break;
        out.append(tmpl.substr(pos, hit - pos));
        out.append(value);
        pos = hit + 2;
        replaced = true;
    }
    out.append(tmpl.substr(pos));
    return replaced ? out : std::string(value);
}

std::string render_template(std::string_view tmpl, const std::vector<std::pair<std::string, std::string>>& vars) {
    std::string out(tmpl);
    for (const auto& [key, value] : vars) {
        const std::string needle = "{{" + key + "}}";
        size_t pos = 0;
        while ((pos = out.find(needle, pos)) != std::string::npos) {
            out.replace(pos, needle.size(), value);
            pos += value.size();
        }
    }
    return out;
}

std::string format_timestamp(double seconds) {
    if (!std::isfinite(seconds) || seconds < 0) seconds = 0;
    const long tenths = std::lround(seconds * 10.0);
    const long h = tenths / 36000;
    const long m = (tenths / 600) % 60;
    const long s = (tenths / 10) % 60;
    const long t = tenths % 10;
    if (h > 0) return std::format("{}:{:02}:{:02}.{}", h, m, s, t);
    return std::format("{:02}:{:02}.{}", m, s, t);
}

std::vector<std::string> split(std::string_view s, char sep) {
    std::vector<std::string> out;
    size_t start = 0;
    while (true) {
        const size_t pos = s.find(sep, start);
        out.emplace_back(s.substr(start, pos == std::string_view::npos ? std::string_view::npos : pos - start));
        if (pos == std::string_view::npos) break;
        start = pos + 1;
    }
    return out;
}

}  // namespace emai
