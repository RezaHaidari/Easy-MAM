#pragma once

#include <string>
#include <string_view>
#include <vector>

namespace emai::unicode {

std::u32string decode_utf8(std::string_view s);  // invalid bytes become U+FFFD
std::string encode_utf8(char32_t cp);
std::string encode_utf8(std::u32string_view s);

bool is_space(char32_t cp);
// Letter / number classification covering Latin, Greek, Cyrillic, Arabic,
// Hebrew, Indic, Thai, CJK and Hangul blocks (no ICU dependency).
bool is_letter(char32_t cp);
bool is_number(char32_t cp);
char32_t to_lower(char32_t cp);
std::string lower_utf8(std::string_view s);

}  // namespace emai::unicode
