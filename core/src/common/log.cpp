#include "common/log.h"

#include <atomic>
#include <cstdio>
#include <mutex>

namespace emai {
namespace {

std::atomic<LogLevel> g_level{LogLevel::Info};
std::mutex g_sink_mutex;
LogSink g_sink;
thread_local LogSink t_tap;

void stderr_sink(LogLevel level, std::string_view message) {
    std::fprintf(stderr, "[emai %.*s] %.*s\n", static_cast<int>(to_string(level).size()),
                 to_string(level).data(), static_cast<int>(message.size()), message.data());
}

}  // namespace

LogLevel parse_log_level(std::string_view name, LogLevel fallback) {
    if (name == "debug") return LogLevel::Debug;
    if (name == "info") return LogLevel::Info;
    if (name == "warn" || name == "warning") return LogLevel::Warn;
    if (name == "error") return LogLevel::Error;
    if (name == "off" || name == "none") return LogLevel::Off;
    return fallback;
}

std::string_view to_string(LogLevel level) {
    switch (level) {
        case LogLevel::Debug: return "debug";
        case LogLevel::Info: return "info";
        case LogLevel::Warn: return "warn";
        case LogLevel::Error: return "error";
        case LogLevel::Off: return "off";
    }
    return "info";
}

void Log::set_level(LogLevel level) { g_level.store(level); }
LogLevel Log::level() { return g_level.load(); }

void Log::set_sink(LogSink sink) {
    std::lock_guard lock(g_sink_mutex);
    g_sink = std::move(sink);
}

void Log::write(LogLevel level, std::string_view message) {
    {
        std::lock_guard lock(g_sink_mutex);
        if (g_sink) {
            g_sink(level, message);
        } else {
            stderr_sink(level, message);
        }
    }
    if (t_tap) t_tap(level, message);
}

ScopedLogTap::ScopedLogTap(LogSink tap) : previous_(std::move(t_tap)) { t_tap = std::move(tap); }
ScopedLogTap::~ScopedLogTap() { t_tap = std::move(previous_); }

}  // namespace emai
