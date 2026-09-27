#include "analysis/annotations.h"

#include <algorithm>
#include <map>
#include <unordered_set>

#include "tokenize/unicode.h"

namespace emai {

Json Annotation::to_json() const {
    Json j{{"id", id},     {"kind", kind},   {"source", source},   {"start", start},       {"end", end}, {"confidence", confidence},
           {"text", text}, {"keywords", keywords}};
    if (!label.empty()) j["label"] = label;
    if (!category.empty()) j["category"] = category;
    if (!data.is_null()) j["data"] = data;
    return j;
}

Annotation Annotation::from_json(const Json& j) {
    Annotation a;
    a.id = get_or<std::string>(j, "id", "");
    a.kind = get_or<std::string>(j, "kind", "");
    a.source = get_or<std::string>(j, "source", "");
    a.start = get_or(j, "start", 0.0);
    a.end = get_or(j, "end", 0.0);
    a.confidence = get_or(j, "confidence", 0.0f);
    a.text = get_or<std::string>(j, "text", "");
    a.label = get_or<std::string>(j, "label", "");
    a.category = get_or<std::string>(j, "category", "");
    a.keywords = get_or<std::vector<std::string>>(j, "keywords", {});
    a.data = get_or<Json>(j, "data", Json());
    return a;
}

std::vector<KeywordCount> AnalysisDocument::keyword_counts() const {
    std::map<std::string, KeywordCount> m;
    for (const Annotation& a : annotations) {
        for (const std::string& k : a.keywords) {
            auto& e = m[k];
            if (e.count == 0 || a.start < e.first) e.first = a.start;
            e.keyword = k;
            ++e.count;
        }
    }
    std::vector<KeywordCount> out;
    for (auto& [_, v] : m) out.push_back(v);
    std::sort(out.begin(), out.end(), [](const auto& a, const auto& b) {
        return a.count != b.count ? a.count > b.count : a.keyword < b.keyword;
    });
    return out;
}

Json AnalysisDocument::to_json() const {
    Json items = Json::array();
    for (const Annotation& a : annotations) items.push_back(a.to_json());
    Json keywords = Json::array();
    for (const KeywordCount& k : keyword_counts()) {
        keywords.push_back({{"keyword", k.keyword}, {"count", k.count}, {"first", k.first}});
    }
    return Json{{"schema", 1},        {"depth", depth},     {"encoder", encoder},
                {"stages", stages},   {"annotations", items}, {"keywords", keywords}};
}

AnalysisDocument AnalysisDocument::from_json(const Json& j) {
    AnalysisDocument d;
    d.depth = get_or<std::string>(j, "depth", "");
    d.encoder = get_or<std::string>(j, "encoder", "");
    d.stages = get_or<std::vector<std::string>>(j, "stages", {});
    for (const Json& a : get_or<Json>(j, "annotations", Json::array())) d.annotations.push_back(Annotation::from_json(a));
    return d;
}

AnalysisDocument AnalysisDocument::load(const fs::path& file) {
    return from_json(parse_json(read_text_file(file), path_to_utf8(file)));
}

void AnalysisDocument::save(const fs::path& file) const { write_file_atomic(file, to_json().dump()); }

// ---- text processing --------------------------------------------------------------------

namespace {

const std::unordered_set<std::string>& stopwords() {
    static const std::unordered_set<std::string> words{
        "a",    "an",   "the",  "and",  "or",   "of",   "in",   "on",    "at",   "to",   "for",  "with", "by",
        "from", "is",   "are",  "was",  "were", "be",   "been", "being", "it",   "its",  "this", "that", "these",
        "those", "as",  "into", "onto", "over", "some", "any",  "there", "their", "his", "her",  "he",   "she",
        "they", "them", "who",  "what", "which", "while", "very", "just", "then", "than", "also", "can",  "do",
        "does", "did",  "has",  "have", "had",  "not",  "no",   "video", "frame", "scene", "shows", "showing", "i",
        "you",  "we",   "me",   "my",   "our",  "your", "one",  "two"};
    return words;
}

bool ends_with(const std::string& s, std::string_view suf) {
    return s.size() >= suf.size() && s.compare(s.size() - suf.size(), suf.size(), suf) == 0;
}

bool is_vowel(char c) { return c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u'; }

}  // namespace

std::string stem(std::string_view word) {
    std::string w(word);
    if (w.size() <= 3) return w;
    if (ends_with(w, "ies") && w.size() > 4) {
        w.resize(w.size() - 3);
        w += 'y';
    } else if (ends_with(w, "sses")) {
        w.resize(w.size() - 2);
    } else if (ends_with(w, "s") && !ends_with(w, "ss") && !ends_with(w, "us") && !ends_with(w, "is")) {
        w.pop_back();
    }
    for (std::string_view suf : {"ing", "ed"}) {
        if (ends_with(w, suf) && w.size() - suf.size() >= 3) {
            const std::string base = w.substr(0, w.size() - suf.size());
            if (std::any_of(base.begin(), base.end(), is_vowel)) {
                w = base;
                // running -> run, stopped -> stop
                if (w.size() >= 3 && w[w.size() - 1] == w[w.size() - 2] && !is_vowel(w.back()) && w.back() != 'l' &&
                    w.back() != 's' && w.back() != 'z') {
                    w.pop_back();
                }
            }
            break;
        }
    }
    if (w.size() > 4 && w.back() == 'e') w.pop_back();  // dance/dancing -> danc
    if (w.size() > 3 && w.back() == 'y') w.back() = 'i';  // party/parties -> parti
    return w;
}

std::vector<std::string> search_terms(std::string_view text) {
    const std::u32string cps = unicode::decode_utf8(text);
    std::vector<std::string> out;
    std::u32string cur;
    auto flush = [&] {
        if (cur.empty()) return;
        const std::string word = unicode::encode_utf8(cur);
        cur.clear();
        if (stopwords().contains(word)) return;
        out.push_back(stem(word));
    };
    for (char32_t c : cps) {
        if (unicode::is_letter(c) || unicode::is_number(c)) {
            cur.push_back(unicode::to_lower(c));
        } else {
            flush();
        }
    }
    flush();
    return out;
}

}  // namespace emai
