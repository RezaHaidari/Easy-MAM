#pragma once

#include <string>
#include <vector>

#include "common/fs.h"

namespace emai {

struct VocabularyEntry {
    std::string name;      // display label and default prompt
    std::string category;  // activity, sport, animal, vehicle, object, scene, people, safety
    std::string safety;    // safety label for content flags, empty otherwise
    std::vector<std::string> prompts;
};

struct Vocabulary {
    std::vector<std::string> templates{"{}"};
    std::vector<VocabularyEntry> entries;

    // {"templates":[...], "categories":{"activity":["walking", {"name":..,"prompts":[..]}]}, "safety":[...]}
    static Vocabulary load(const fs::path& file);
};

}  // namespace emai
