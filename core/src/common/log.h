#pragma once

#include <format>
#include <functional>
#include <string>
#include <string_view>

namespace emai {

enum class LogLevel { Debug = 0, Info = 1, Warn = 2, Error = 3, Off = 4 };

LogLevel parse_log_level(std::string_view name, LogLevel fallback = LogLevel::Info);
std::string_view to_string(LogLevel level);

using LogSink = std::function<void(LogLevel, std::string_view)>;

// Process-wide logger. The default sink writes to stderr; the C API lets the
// host (Flutter) install its own sink.
class Log {
public:
    static void set_level(LogLevel level);
    static LogLevel level();
    static void set_sink(LogSink sink);  // nullptr restores the stderr sink
    static void write(LogLevel level, std::string_view message);
    static bool enabled(LogLevel level) { return level >= Log::level(); }
};

// While alive, messages written on the current thread are also passed to
// `tap`. Jobs use it to attach their log lines to their own event stream.
class ScopedLogTap {
public:
    explicit ScopedLogTap(LogSink tap);
    ~ScopedLogTap();
    ScopedLogTap(const ScopedLogTap&) = delete;
    ScopedLogTap& operator=(const ScopedLogTap&) = delete;

private:
    LogSink previous_;
};

template <class... Args>
void log_debug(std::format_string<Args...> fmt, Args&&... args) {
    if (Log::enabled(LogLevel::Debug)) Log::write(LogLevel::Debug, std::format(fmt, std::forward<Args>(args)...));
}
template <class... Args>
void log_info(std::format_string<Args...> fmt, Args&&... args) {
    if (Log::enabled(LogLevel::Info)) Log::write(LogLevel::Info, std::format(fmt, std::forward<Args>(args)...));
}
template <class... Args>
void log_warn(std::format_string<Args...> fmt, Args&&... args) {
    if (Log::enabled(LogLevel::Warn)) Log::write(LogLevel::Warn, std::format(fmt, std::forward<Args>(args)...));
}
template <class... Args>
void log_error(std::format_string<Args...> fmt, Args&&... args) {
    if (Log::enabled(LogLevel::Error)) Log::write(LogLevel::Error, std::format(fmt, std::forward<Args>(args)...));
}

}  // namespace emai
