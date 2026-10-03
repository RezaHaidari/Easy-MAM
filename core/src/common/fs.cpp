#include "common/fs.h"

#include <fstream>
#include <mutex>
#include <random>
#include <shared_mutex>
#include <sstream>
#include <vector>

#include "common/error.h"

namespace emai {

fs::path path_from_utf8(std::string_view utf8) {
    return fs::path(std::u8string(reinterpret_cast<const char8_t*>(utf8.data()), utf8.size()));
}

std::string path_to_utf8(const fs::path& path) {
    const std::u8string s = path.u8string();
    return std::string(reinterpret_cast<const char*>(s.data()), s.size());
}

std::string read_binary_file(const fs::path& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw Error(ErrorCode::NotFound, "cannot open file: " + path_to_utf8(path));
    std::ostringstream ss;
    ss << in.rdbuf();
    return ss.str();
}

std::string read_text_file(const fs::path& path) { return read_binary_file(path); }

namespace {

struct WriteObservers {
    std::shared_mutex mutex;
    int next = 1;
    std::vector<std::pair<int, FileWriteObserver>> list;
};

WriteObservers& write_observers() {
    static WriteObservers* observers = new WriteObservers;  // never destroyed: used at exit
    return *observers;
}

void notify_written(const fs::path& path) {
    WriteObservers& o = write_observers();
    std::shared_lock lock(o.mutex);
    for (const auto& [_, f] : o.list) f(path);
}

}  // namespace

int add_file_write_observer(FileWriteObserver observer) {
    WriteObservers& o = write_observers();
    std::unique_lock lock(o.mutex);
    const int id = o.next++;
    o.list.emplace_back(id, std::move(observer));
    return id;
}

void remove_file_write_observer(int id) {
    WriteObservers& o = write_observers();
    std::unique_lock lock(o.mutex);
    std::erase_if(o.list, [id](const auto& e) { return e.first == id; });
}

void write_file_atomic(const fs::path& path, std::string_view contents) {
    std::error_code ec;
    if (path.has_parent_path()) fs::create_directories(path.parent_path(), ec);
    std::random_device rd;
    fs::path tmp = path;
    tmp += ".tmp" + std::to_string(rd());
    {
        std::ofstream out(tmp, std::ios::binary | std::ios::trunc);
        if (!out) throw Error(ErrorCode::Io, "cannot write file: " + path_to_utf8(tmp));
        out.write(contents.data(), static_cast<std::streamsize>(contents.size()));
        if (!out) throw Error(ErrorCode::Io, "write failed: " + path_to_utf8(tmp));
    }
    fs::rename(tmp, path, ec);
    if (ec) {
        fs::remove(path, ec);
        fs::rename(tmp, path, ec);
        if (ec) throw Error(ErrorCode::Io, "cannot replace file: " + path_to_utf8(path) + ": " + ec.message());
    }
    notify_written(path);
}

}  // namespace emai
