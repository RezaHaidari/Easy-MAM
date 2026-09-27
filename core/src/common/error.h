#pragma once

#include <stdexcept>
#include <string>
#include <string_view>

namespace emai {

// Error categories surfaced through the C API as stable string codes.
enum class ErrorCode {
    InvalidArgument,
    NotFound,
    Io,
    Decode,
    Model,
    Unsupported,
    NotIndexed,
    Cancelled,
    Internal,
};

std::string_view to_string(ErrorCode code);

// All recoverable failures inside the core are reported by throwing Error.
// Exceptions never cross the C ABI: api/c_api.cpp and the job runners catch them.
class Error : public std::runtime_error {
public:
    Error(ErrorCode code, const std::string& message) : std::runtime_error(message), code_(code) {}
    ErrorCode code() const noexcept { return code_; }

private:
    ErrorCode code_;
};

class Cancelled : public Error {
public:
    Cancelled() : Error(ErrorCode::Cancelled, "cancelled") {}
};

}  // namespace emai
