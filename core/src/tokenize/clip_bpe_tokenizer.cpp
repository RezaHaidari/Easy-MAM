#include "tokenize/clip_bpe_tokenizer.h"

#include <climits>

#include "common/error.h"
#include "common/fs.h"
#include "tokenize/unicode.h"

namespace emai {
namespace {

// GPT-2/CLIP reversible byte -> printable unicode mapping.
std::array<std::string, 256> make_byte_encoder() {
    std::vector<int> bs;
    for (int b = '!'; b <= '~'; ++b) bs.push_back(b);
    for (int b = 0xA1; b <= 0xAC; ++b) bs.push_back(b);
    for (int b = 0xAE; b <= 0xFF; ++b) bs.push_back(b);
    std::array<bool, 256> present{};
    for (int b : bs) present[static_cast<size_t>(b)] = true;
    std::array<std::string, 256> enc;
    int n = 0;
    for (int b = 0; b < 256; ++b) {
        const char32_t cp = present[static_cast<size_t>(b)] ? static_cast<char32_t>(b) : static_cast<char32_t>(256 + n++);
        enc[static_cast<size_t>(b)] = unicode::encode_utf8(cp);
    }
    return enc;
}

std::u32string whitespace_clean_lower(std::string_view text) {
    const std::u32string in = unicode::decode_utf8(text);
    std::u32string out;
    bool pending_space = false;
    for (char32_t cp : in) {
        if (unicode::is_space(cp)) {
            pending_space = !out.empty();
            continue;
        }
        if (pending_space) out.push_back(U' ');
        pending_space = false;
        out.push_back(unicode::to_lower(cp));
    }
    return out;
}

bool match_at(const std::u32string& s, size_t i, std::u32string_view lit) {
    return s.compare(i, lit.size(), lit) == 0;
}

}  // namespace

ClipBpeTokenizer ClipBpeTokenizer::from_params(const Json& params, const ModelSpec& spec) {
    Options o;
    o.bos_token = get_or(params, "bos_token", o.bos_token);
    o.eos_token = get_or(params, "eos_token", o.eos_token);
    o.pad_id = get_or<int64_t>(params, "pad_id", o.pad_id);
    const fs::path file = resolve_model_file(spec, get_or<std::string>(params, "file", "tokenizer.json"));
    return from_tokenizer_json(parse_json(read_text_file(file), path_to_utf8(file)), o);
}

ClipBpeTokenizer ClipBpeTokenizer::from_tokenizer_json(const Json& tj, Options options) {
    ClipBpeTokenizer t;
    t.options_ = std::move(options);
    t.byte_encoder_ = make_byte_encoder();
    const Json model = get_or<Json>(tj, "model", Json::object());
    const Json vocab = get_or<Json>(model, "vocab", Json::object());
    if (!vocab.is_object() || vocab.empty()) throw Error(ErrorCode::Model, "tokenizer.json has no model.vocab");
    for (const auto& [token, id] : vocab.items()) t.vocab_[token] = id.get<int64_t>();
    // Special tokens may live in added_tokens rather than the BPE vocab.
    for (const Json& added : get_or<Json>(tj, "added_tokens", Json::array())) {
        t.vocab_[get_or<std::string>(added, "content", "")] = get_or<int64_t>(added, "id", -1);
    }
    int rank = 0;
    for (const Json& m : get_or<Json>(model, "merges", Json::array())) {
        std::string a, b;
        if (m.is_string()) {
            const std::string s = m.get<std::string>();
            const size_t sp = s.find(' ');
            if (sp == std::string::npos) continue;
            a = s.substr(0, sp);
            b = s.substr(sp + 1);
        } else if (m.is_array() && m.size() == 2) {
            a = m[0].get<std::string>();
            b = m[1].get<std::string>();
        } else {
            continue;
        }
        t.merge_ranks_.emplace(std::make_pair(std::move(a), std::move(b)), rank++);
    }
    auto find_id = [&](const std::string& tok) {
        const auto it = t.vocab_.find(tok);
        if (it == t.vocab_.end()) throw Error(ErrorCode::Model, "tokenizer vocab has no special token " + tok);
        return it->second;
    };
    t.bos_id_ = find_id(t.options_.bos_token);
    t.eos_id_ = find_id(t.options_.eos_token);
    return t;
}

std::vector<std::string> ClipBpeTokenizer::pre_tokenize(std::string_view text) const {
    // Equivalent of open_clip's pattern: 's|'t|'re|'ve|'m|'ll|'d|[\p{L}]+|[\p{N}]|[^\s\p{L}\p{N}]+
    // Special tokens typed by the user are plain text (as in open_clip), never control tokens.
    const std::u32string s = whitespace_clean_lower(text);
    std::vector<std::string> words;
    size_t i = 0;
    while (i < s.size()) {
        const char32_t c = s[i];
        if (unicode::is_space(c)) {
            ++i;
            continue;
        }
        if (c == U'\'') {
            bool matched = false;
            for (std::u32string_view suf : {U"'s", U"'t", U"'re", U"'ve", U"'m", U"'ll", U"'d"}) {
                if (match_at(s, i, suf)) {
                    words.push_back(unicode::encode_utf8(suf));
                    i += suf.size();
                    matched = true;
                    break;
                }
            }
            if (matched) continue;
        }
        size_t j = i;
        if (unicode::is_letter(c)) {
            while (j < s.size() && unicode::is_letter(s[j])) ++j;
        } else if (unicode::is_number(c)) {
            j = i + 1;
        } else {
            while (j < s.size() && !unicode::is_space(s[j]) && !unicode::is_letter(s[j]) && !unicode::is_number(s[j])) ++j;
            if (j == i) j = i + 1;
        }
        words.push_back(unicode::encode_utf8(std::u32string_view(s).substr(i, j - i)));
        i = j;
    }
    return words;
}

std::vector<std::string> ClipBpeTokenizer::bpe(const std::string& token) const {
    {
        std::lock_guard lock(*cache_mutex_);
        const auto it = cache_.find(token);
        if (it != cache_.end()) return it->second;
    }
    // Byte-encode, then split into unicode symbols; the last one carries "</w>".
    std::vector<std::string> word;
    std::string encoded;
    for (unsigned char b : token) encoded += byte_encoder_[b];
    const std::u32string cps = unicode::decode_utf8(encoded);
    for (size_t k = 0; k < cps.size(); ++k) {
        std::string sym = unicode::encode_utf8(cps[k]);
        if (k + 1 == cps.size()) sym += "</w>";
        word.push_back(std::move(sym));
    }
    while (word.size() > 1) {
        int best_rank = INT_MAX;
        size_t best = 0;
        for (size_t k = 0; k + 1 < word.size(); ++k) {
            const auto it = merge_ranks_.find({word[k], word[k + 1]});
            if (it != merge_ranks_.end() && it->second < best_rank) {
                best_rank = it->second;
                best = k;
            }
        }
        if (best_rank == INT_MAX) break;
        const std::string first = word[best], second = word[best + 1];
        std::vector<std::string> merged;
        for (size_t k = 0; k < word.size();) {
            if (k + 1 < word.size() && word[k] == first && word[k + 1] == second) {
                merged.push_back(first + second);
                k += 2;
            } else {
                merged.push_back(word[k]);
                ++k;
            }
        }
        word = std::move(merged);
    }
    std::lock_guard lock(*cache_mutex_);
    if (cache_.size() > 20000) cache_.clear();
    cache_.emplace(token, word);
    return word;
}

std::vector<int64_t> ClipBpeTokenizer::encode(std::string_view text, int max_length) const {
    std::vector<int64_t> ids{bos_id_};
    for (const std::string& w : pre_tokenize(text)) {
        for (const std::string& piece : bpe(w)) {
            const auto it = vocab_.find(piece);
            if (it != vocab_.end()) ids.push_back(it->second);
        }
    }
    ids.push_back(eos_id_);
    if (max_length > 0 && static_cast<int>(ids.size()) > max_length) {
        ids.resize(static_cast<size_t>(max_length));
        ids.back() = eos_id_;
    }
    return ids;
}

}  // namespace emai
