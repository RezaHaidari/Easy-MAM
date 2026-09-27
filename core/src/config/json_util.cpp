#include "config/json_util.h"

#include <algorithm>
#include <vector>

#include "common/error.h"
#include "common/log.h"

namespace emai {

void throw_config_type_error(std::string_view key, const char* detail) {
    throw Error(ErrorCode::InvalidArgument, "config key '" + std::string(key) + "': " + detail);
}

void warn_unknown_keys(const Json& obj, std::initializer_list<std::string_view> known, std::string_view context) {
    if (!obj.is_object()) return;
    for (const auto& [key, _] : obj.items()) {
        if (std::find(known.begin(), known.end(), key) == known.end()) {
            log_warn("unknown config key '{}' in {}", key, context);
        }
    }
}

Json parse_json(std::string_view text, std::string_view context) {
    try {
        return Json::parse(text.begin(), text.end());
    } catch (const Json::exception& e) {
        throw Error(ErrorCode::InvalidArgument, "invalid JSON in " + std::string(context) + ": " + e.what());
    }
}

}  // namespace emai
