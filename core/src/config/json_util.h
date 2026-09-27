#pragma once

#include <initializer_list>
#include <nlohmann/json.hpp>
#include <string>
#include <string_view>

namespace emai {

using Json = nlohmann::json;

[[noreturn]] void throw_config_type_error(std::string_view key, const char* detail);

// Read an optional field, falling back to `fallback` when missing or null.
// Throws Error(InvalidArgument) with the offending key when the type is wrong.
template <class T>
T get_or(const Json& obj, std::string_view key, T fallback) {
    if (!obj.is_object()) return fallback;
    const auto it = obj.find(std::string(key));
    if (it == obj.end() || it->is_null()) return fallback;
    try {
        return it->template get<T>();
    } catch (const Json::exception& e) {
        throw_config_type_error(key, e.what());
    }
}

// Log a warning for keys in `obj` that are not in `known` (typos in config files).
void warn_unknown_keys(const Json& obj, std::initializer_list<std::string_view> known, std::string_view context);

Json parse_json(std::string_view text, std::string_view context);

}  // namespace emai
