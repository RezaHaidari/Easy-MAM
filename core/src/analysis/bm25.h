#pragma once

#include <string>
#include <unordered_map>
#include <vector>

namespace emai {

// Okapi BM25 over pre-tokenized documents (see search_terms()).
class Bm25Index {
public:
    struct Hit {
        size_t doc = 0;
        double score = 0;
        int matched_terms = 0;  // distinct query terms found in the document
    };

    explicit Bm25Index(double k1 = 1.2, double b = 0.75) : k1_(k1), b_(b) {}

    // Returns the document number.
    size_t add(const std::vector<std::string>& terms);
    size_t size() const { return lengths_.size(); }

    // Documents containing at least one query term, best first.
    std::vector<Hit> search(const std::vector<std::string>& query_terms) const;

private:
    double k1_, b_;
    size_t total_length_ = 0;
    std::vector<size_t> lengths_;
    // term -> (doc, term frequency)
    std::unordered_map<std::string, std::vector<std::pair<size_t, int>>> postings_;
};

}  // namespace emai
