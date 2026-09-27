#include <doctest/doctest.h>

#include "common/error.h"
#include "tokenize/clip_bpe_tokenizer.h"
#include "tokenize/unicode.h"

using namespace emai;

namespace {

// A tiny CLIP-style tokenizer.json: all single byte symbols (with and without
// "</w>") plus merges that build the word "red".
Json tiny_clip_tokenizer() {
    // bytes_to_unicode printable set used by CLIP (only ASCII needed here).
    Json vocab = Json::object();
    int64_t id = 0;
    for (int c = '!'; c <= '~'; ++c) vocab[std::string(1, static_cast<char>(c))] = id++;
    for (int c = '!'; c <= '~'; ++c) vocab[std::string(1, static_cast<char>(c)) + "</w>"] = id++;
    vocab["re"] = id++;
    vocab["red</w>"] = id++;
    vocab["<|startoftext|>"] = id++;
    vocab["<|endoftext|>"] = id++;
    return Json{{"model", {{"type", "BPE"}, {"vocab", vocab}, {"merges", Json::array({"r e", "re d</w>"})}}}};
}

}  // namespace

TEST_CASE("unicode classification and utf-8 round trip") {
    const std::string s = "Café ۱۲ 你好";
    CHECK(unicode::encode_utf8(unicode::decode_utf8(s)) == s);
    CHECK(unicode::is_letter(U'é'));
    CHECK(unicode::is_letter(U'你'));
    CHECK(unicode::is_letter(U'ب'));
    CHECK(unicode::is_number(U'۱'));
    CHECK_FALSE(unicode::is_letter(U'!'));
    CHECK(unicode::lower_utf8("ÀBÇ Дом") == "àbç дом");
}

TEST_CASE("CLIP pre-tokenization follows the reference regex") {
    const auto t = ClipBpeTokenizer::from_tokenizer_json(tiny_clip_tokenizer(), {});
    CHECK(t.pre_tokenize("  A red,  CAR's 42!! ") ==
          std::vector<std::string>{"a", "red", ",", "car", "'s", "4", "2", "!!"});
}

TEST_CASE("CLIP BPE encodes, merges and wraps with special tokens") {
    const Json tj = tiny_clip_tokenizer();
    const auto t = ClipBpeTokenizer::from_tokenizer_json(tj, {});
    const auto& v = tj["model"]["vocab"];
    const int64_t bos = v["<|startoftext|>"], eos = v["<|endoftext|>"];
    const auto ids = t.encode("Red!", 77);
    CHECK(ids == std::vector<int64_t>{bos, v["red</w>"].get<int64_t>(), v["!</w>"].get<int64_t>(), eos});
    // "rex" has no "re x</w>" merge: r+e merge first, then x</w> stays.
    CHECK(t.encode("rex", 77) ==
          std::vector<int64_t>{bos, v["re"].get<int64_t>(), v["x</w>"].get<int64_t>(), eos});
    // Truncation keeps the end-of-text token last.
    const auto cut = t.encode("red red red red", 3);
    CHECK(cut.size() == 3);
    CHECK(cut.back() == eos);
    CHECK(t.pad_id() == 0);
}

TEST_CASE("missing special tokens are reported") {
    Json tj = tiny_clip_tokenizer();
    tj["model"]["vocab"].erase("<|endoftext|>");
    CHECK_THROWS_AS(ClipBpeTokenizer::from_tokenizer_json(tj, {}), Error);
}
