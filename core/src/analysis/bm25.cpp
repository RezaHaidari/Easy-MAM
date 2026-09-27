#include "analysis/bm25.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <unordered_set>

namespace emai {

size_t Bm25Index::add(const std::vector<std::string>& terms) {
    const size_t doc = lengths_.size();
    std::map<std::string, int> tf;
    for (const auto& t : terms) ++tf[t];
    for (const auto& [t, n] : tf) postings_[t].emplace_back(doc, n);
    lengths_.push_back(terms.size());
    total_length_ += terms.size();
    return doc;
}

std::vector<Bm25Index::Hit> Bm25Index::search(const std::vector<std::string>& query_terms) const {
    const double n_docs = static_cast<double>(lengths_.size());
    if (n_docs == 0) return {};
    const double avg_len = std::max(1.0, static_cast<double>(total_length_) / n_docs);
    std::unordered_map<size_t, Hit> hits;
    std::unordered_set<std::string> seen;
    for (const std::string& term : query_terms) {
        if (!seen.insert(term).second) continue;
        const auto it = postings_.find(term);
        if (it == postings_.end()) continue;
        const double df = static_cast<double>(it->second.size());
        const double idf = std::log(1.0 + (n_docs - df + 0.5) / (df + 0.5));
        for (const auto& [doc, tf] : it->second) {
            const double len = static_cast<double>(lengths_[doc]);
            const double s = idf * tf * (k1_ + 1) / (tf + k1_ * (1 - b_ + b_ * len / avg_len));
            Hit& h = hits[doc];
            h.doc = doc;
            h.score += s;
            ++h.matched_terms;
        }
    }
    std::vector<Hit> out;
    out.reserve(hits.size());
    for (auto& [_, h] : hits) out.push_back(h);
    std::sort(out.begin(), out.end(), [](const Hit& a, const Hit& b) {
        return a.score != b.score ? a.score > b.score : a.doc < b.doc;
    });
    return out;
}

}  // namespace emai
