#pragma once

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <memory>
#include <mutex>

#include "common/error.h"

namespace emai {

// Engine-wide pause (mobile apps leaving the foreground, thermal limits): every job
// waits at its next cancellation point until resumed. No model work runs meanwhile.
class PauseGate {
public:
    void set(bool paused) {
        {
            std::lock_guard lock(mutex_);
            paused_.store(paused, std::memory_order_relaxed);
        }
        cv_.notify_all();
    }
    bool paused() const noexcept { return paused_.load(std::memory_order_relaxed); }

    // Blocks while paused, returning early once `stop` is set (a cancelled job).
    void wait(const std::atomic<bool>& stop) const {
        std::unique_lock lock(mutex_);
        while (paused() && !stop.load(std::memory_order_relaxed)) {
            cv_.wait_for(lock, std::chrono::milliseconds(200));
        }
    }

private:
    mutable std::mutex mutex_;
    mutable std::condition_variable cv_;
    std::atomic<bool> paused_{false};
};

// Cooperative cancellation flag shared between a job and whoever may cancel it.
// Tokens made with a gate also wait there while the engine is paused.
class CancelToken {
public:
    CancelToken() = default;
    explicit CancelToken(std::shared_ptr<const PauseGate> gate) : gate_(std::move(gate)) {}

    void cancel() noexcept { cancelled_.store(true, std::memory_order_relaxed); }
    bool is_cancelled() const noexcept { return cancelled_.load(std::memory_order_relaxed); }
    // Waits while paused (a safe point: no model work in flight), then throws if cancelled.
    void throw_if_cancelled() const {
        wait_if_paused();
        if (is_cancelled()) throw Cancelled();
    }
    void wait_if_paused() const {
        if (gate_ && gate_->paused()) gate_->wait(cancelled_);
    }

private:
    std::atomic<bool> cancelled_{false};
    std::shared_ptr<const PauseGate> gate_;
};

}  // namespace emai
