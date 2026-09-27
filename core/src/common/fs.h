#pragma once

#include <filesystem>
#include <string>
#include <string_view>

namespace emai {

namespace fs = std::filesystem;

// Build a path from a UTF-8 string (correct on Windows, where paths are wide).
fs::path path_from_utf8(std::string_view utf8);
std::string path_to_utf8(const fs::path& path);

std::string read_text_file(const fs::path& path);
std::string read_binary_file(const fs::path& path);

// Write via a temporary file + rename so readers never observe partial files.
void write_file_atomic(const fs::path& path, std::string_view contents);

}  // namespace emai
