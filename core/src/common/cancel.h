#pragma once

#include <atomic>

#include "common/error.h"

namespace emai {

// Cooperative cancellation flag shared between a job and whoever may cancel it.
class CancelToken {
public:
    void cancel() noexcept { cancelled_.store(true, std::memory_order_relaxed); }
    bool is_cancelled() const noexcept { return cancelled_.load(std::memory_order_relaxed); }
    void throw_if_cancelled() const {
        if (is_cancelled()) throw Cancelled();
    }

private:
    std::atomic<bool> cancelled_{false};
};

}  // namespace emai
