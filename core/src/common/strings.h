#pragma once

#include <string>
#include <string_view>
#include <vector>

namespace emai {

std::string trim(std::string_view s);
std::vector<std::string> split(std::string_view s, char sep);
std::string to_lower_ascii(std::string_view s);
bool starts_with(std::string_view s, std::string_view prefix);

// Replace every "{}" in `tmpl` with `value` (prompt templates like "a photo of {}.").
std::string apply_prompt_template(std::string_view tmpl, std::string_view value);

// Replace "{{name}}" placeholders using the given key/value pairs.
std::string render_template(std::string_view tmpl, const std::vector<std::pair<std::string, std::string>>& vars);

// "mm:ss.s" or "h:mm:ss.s".
std::string format_timestamp(double seconds);

}  // namespace emai
