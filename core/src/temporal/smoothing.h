#pragma once

#include <cstdint>
#include <span>
#include <vector>

#include "config/pipeline_config.h"

namespace emai {

// Number of samples covering `window_sec` at `fps`, rounded to an odd count >= 1.
int window_frames(double window_sec, double fps);

// Centered filters; the window shrinks symmetrically at the edges.
std::vector<float> median_filter(std::span<const float> x, int window);
std::vector<float> mean_filter(std::span<const float> x, int window);
std::vector<float> smooth(std::span<const float> x, SmoothingFilter filter, int window);

// Binary decisions (1 = concept present).
std::vector<uint8_t> threshold_mask(std::span<const float> p, float threshold);

// Keep runs with p >= exit that contain at least one sample with p >= enter.
std::vector<uint8_t> hysteresis_mask(std::span<const float> p, float enter, float exit);

// Two-state HMM decoded with Viterbi. Emission scores are log-likelihood ratios
// against `threshold`; each state change costs `switch_penalty` nats. A larger
// penalty yields fewer, longer segments.
std::vector<uint8_t> viterbi_mask(std::span<const float> p, float threshold, float switch_penalty);

std::vector<uint8_t> decide(std::span<const float> p, const SmoothingOptions& options);

}  // namespace emai
