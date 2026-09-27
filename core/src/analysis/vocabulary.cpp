#include "analysis/vocabulary.h"

#include "config/json_util.h"

namespace emai {
namespace {

VocabularyEntry parse_entry(const Json& e, const std::string& category) {
    VocabularyEntry v;
    v.category = category;
    if (e.is_string()) {
        v.name = e.get<std::string>();
    } else {
        v.name = get_or<std::string>(e, "name", "");
        v.prompts = get_or<std::vector<std::string>>(e, "prompts", {});
        v.safety = get_or<std::string>(e, "safety", "");
        v.category = get_or<std::string>(e, "category", category);
    }
    return v;
}

}  // namespace

Vocabulary Vocabulary::load(const fs::path& file) {
    const Json j = parse_json(read_text_file(file), path_to_utf8(file));
    Vocabulary v;
    v.templates = get_or<std::vector<std::string>>(j, "templates", v.templates);
    const Json categories = get_or<Json>(j, "categories", Json::object());
    for (const auto& [category, list] : categories.items()) {
        for (const Json& e : list) {
            VocabularyEntry entry = parse_entry(e, category);
            if (!entry.name.empty()) v.entries.push_back(std::move(entry));
        }
    }
    for (const Json& e : get_or<Json>(j, "safety", Json::array())) {
        VocabularyEntry entry = parse_entry(e, "safety");
        if (entry.safety.empty()) entry.safety = entry.name;
        if (!entry.name.empty()) v.entries.push_back(std::move(entry));
    }
    return v;
}

}  // namespace emai
