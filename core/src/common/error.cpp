#include "common/error.h"

namespace emai {

std::string_view to_string(ErrorCode code) {
    switch (code) {
        case ErrorCode::InvalidArgument: return "invalid_argument";
        case ErrorCode::NotFound: return "not_found";
        case ErrorCode::Io: return "io";
        case ErrorCode::Decode: return "decode";
        case ErrorCode::Model: return "model";
        case ErrorCode::Unsupported: return "unsupported";
        case ErrorCode::NotIndexed: return "not_indexed";
        case ErrorCode::Cancelled: return "cancelled";
        case ErrorCode::Internal: return "internal";
    }
    return "internal";
}

}  // namespace emai
