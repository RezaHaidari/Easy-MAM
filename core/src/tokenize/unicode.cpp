#include "tokenize/unicode.h"

namespace emai::unicode {

std::u32string decode_utf8(std::string_view s) {
    std::u32string out;
    out.reserve(s.size());
    size_t i = 0;
    while (i < s.size()) {
        const auto c = static_cast<unsigned char>(s[i]);
        char32_t cp = 0xFFFD;
        size_t len = 1;
        if (c < 0x80) {
            cp = c;
        } else if ((c >> 5) == 0x6 && i + 1 < s.size()) {
            cp = ((c & 0x1Fu) << 6) | (static_cast<unsigned char>(s[i + 1]) & 0x3Fu);
            len = 2;
        } else if ((c >> 4) == 0xE && i + 2 < s.size()) {
            cp = ((c & 0x0Fu) << 12) | ((static_cast<unsigned char>(s[i + 1]) & 0x3Fu) << 6) |
                 (static_cast<unsigned char>(s[i + 2]) & 0x3Fu);
            len = 3;
        } else if ((c >> 3) == 0x1E && i + 3 < s.size()) {
            cp = ((c & 0x07u) << 18) | ((static_cast<unsigned char>(s[i + 1]) & 0x3Fu) << 12) |
                 ((static_cast<unsigned char>(s[i + 2]) & 0x3Fu) << 6) | (static_cast<unsigned char>(s[i + 3]) & 0x3Fu);
            len = 4;
        }
        out.push_back(cp);
        i += len;
    }
    return out;
}

std::string encode_utf8(char32_t cp) {
    std::string out;
    if (cp < 0x80) {
        out.push_back(static_cast<char>(cp));
    } else if (cp < 0x800) {
        out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp < 0x10000) {
        out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else {
        out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
    return out;
}

std::string encode_utf8(std::u32string_view s) {
    std::string out;
    for (char32_t cp : s) out += encode_utf8(cp);
    return out;
}

bool is_space(char32_t cp) {
    return cp == ' ' || (cp >= 0x09 && cp <= 0x0D) || cp == 0x85 || cp == 0xA0 || cp == 0x1680 ||
           (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 || cp == 0x2029 || cp == 0x202F || cp == 0x205F ||
           cp == 0x3000;
}

bool is_number(char32_t cp) {
    return (cp >= '0' && cp <= '9') || (cp >= 0x660 && cp <= 0x669) || (cp >= 0x6F0 && cp <= 0x6F9) ||
           (cp >= 0x966 && cp <= 0x96F) || (cp >= 0xFF10 && cp <= 0xFF19) || cp == 0xB2 || cp == 0xB3 || cp == 0xB9 ||
           (cp >= 0xBC && cp <= 0xBE) || (cp >= 0x2070 && cp <= 0x2079) || (cp >= 0x2080 && cp <= 0x2089) ||
           (cp >= 0x2150 && cp <= 0x2189) || (cp >= 0x2460 && cp <= 0x249B);
}

bool is_letter(char32_t cp) {
    if (cp < 0x80) return (cp >= 'a' && cp <= 'z') || (cp >= 'A' && cp <= 'Z');
    if (cp == 0xAA || cp == 0xB5 || cp == 0xBA) return true;
    if (cp >= 0xC0 && cp <= 0x24F) return cp != 0xD7 && cp != 0xF7;  // Latin-1 supplement + Latin extended
    if (cp >= 0x250 && cp <= 0x2C1) return true;                      // IPA, modifier letters
    if (cp >= 0x370 && cp <= 0x3FF) return cp != 0x37E && cp != 0x387 && cp != 0x375;  // Greek
    if (cp >= 0x400 && cp <= 0x52F) return !(cp >= 0x482 && cp <= 0x489);             // Cyrillic
    if (cp >= 0x531 && cp <= 0x587) return true;                                       // Armenian
    if (cp >= 0x5D0 && cp <= 0x5F2) return true;                                       // Hebrew
    if (cp >= 0x620 && cp <= 0x64A) return true;                                       // Arabic
    if (cp >= 0x66E && cp <= 0x6D3) return cp != 0x6D4;
    if (cp >= 0x6FA && cp <= 0x6FF) return true;
    if (cp >= 0x900 && cp <= 0xDFF) return !is_number(cp) && cp != 0x964 && cp != 0x965;  // Indic scripts
    if (cp >= 0xE01 && cp <= 0xE4E) return true;                                           // Thai
    if (cp >= 0x10A0 && cp <= 0x10FF) return true;                                         // Georgian
    if (cp >= 0x1100 && cp <= 0x11FF) return true;                                         // Hangul Jamo
    if (cp >= 0x1E00 && cp <= 0x1FFF) return true;                                         // Latin/Greek extended
    if (cp >= 0x3041 && cp <= 0x30FF) return cp != 0x30FB;                                 // Kana
    if (cp >= 0x3400 && cp <= 0x4DBF) return true;                                         // CJK ext A
    if (cp >= 0x4E00 && cp <= 0x9FFF) return true;                                         // CJK
    if (cp >= 0xAC00 && cp <= 0xD7A3) return true;                                         // Hangul syllables
    if (cp >= 0xF900 && cp <= 0xFAFF) return true;                                         // CJK compatibility
    if (cp >= 0xFB1D && cp <= 0xFDFF) return true;                                         // Hebrew/Arabic forms
    if (cp >= 0xFE70 && cp <= 0xFEFC) return true;                                         // Arabic forms B
    if ((cp >= 0xFF21 && cp <= 0xFF3A) || (cp >= 0xFF41 && cp <= 0xFF5A)) return true;     // fullwidth Latin
    if (cp >= 0x20000 && cp <= 0x2FA1F) return true;                                       // CJK ext B+
    return false;
}

char32_t to_lower(char32_t cp) {
    if (cp >= 'A' && cp <= 'Z') return cp + 32;
    if ((cp >= 0xC0 && cp <= 0xDE) && cp != 0xD7) return cp + 32;
    if (cp >= 0x100 && cp <= 0x17F && cp != 0x130 && cp != 0x131 && cp != 0x138 && cp != 0x149 && cp != 0x17F) {
        // Latin Extended-A alternates upper/lower (with a shift in 0x139..0x148 and 0x179..0x17E).
        if ((cp >= 0x139 && cp <= 0x148) || (cp >= 0x179 && cp <= 0x17E)) return (cp % 2 == 1) ? cp + 1 : cp;
        return (cp % 2 == 0) ? cp + 1 : cp;
    }
    if (cp >= 0x391 && cp <= 0x3AB && cp != 0x3A2) return cp + 32;  // Greek
    if (cp >= 0x410 && cp <= 0x42F) return cp + 32;                 // Cyrillic
    if (cp >= 0x400 && cp <= 0x40F) return cp + 80;
    if (cp >= 0xFF21 && cp <= 0xFF3A) return cp + 32;               // fullwidth
    return cp;
}

std::string lower_utf8(std::string_view s) {
    std::u32string cps = decode_utf8(s);
    for (char32_t& c : cps) c = to_lower(c);
    return encode_utf8(cps);
}

}  // namespace emai::unicode
