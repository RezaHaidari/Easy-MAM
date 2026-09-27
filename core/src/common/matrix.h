#pragma once

#include <cmath>
#include <cstddef>
#include <span>
#include <vector>

namespace emai {

// Dense row-major float matrix (rows = items, cols = embedding dimension).
struct Matrix {
    int rows = 0;
    int cols = 0;
    std::vector<float> data;

    Matrix() = default;
    Matrix(int r, int c) : rows(r), cols(c), data(static_cast<size_t>(r) * static_cast<size_t>(c), 0.0f) {}

    std::span<float> row(int r) { return {data.data() + static_cast<size_t>(r) * cols, static_cast<size_t>(cols)}; }
    std::span<const float> row(int r) const {
        return {data.data() + static_cast<size_t>(r) * cols, static_cast<size_t>(cols)};
    }
    bool empty() const { return rows == 0; }

    void append_rows(const Matrix& other) {
        if (empty()) cols = other.cols;
        data.insert(data.end(), other.data.begin(), other.data.end());
        rows += other.rows;
    }
};

inline float dot(std::span<const float> a, std::span<const float> b) {
    float s = 0.0f;
    const size_t n = a.size() < b.size() ? a.size() : b.size();
    for (size_t i = 0; i < n; ++i) s += a[i] * b[i];
    return s;
}

inline void l2_normalize(std::span<float> v) {
    float s = 0.0f;
    for (float x : v) s += x * x;
    const float n = std::sqrt(s);
    if (n > 1e-12f) {
        for (float& x : v) x /= n;
    }
}

inline void l2_normalize_rows(Matrix& m) {
    for (int r = 0; r < m.rows; ++r) l2_normalize(m.row(r));
}

}  // namespace emai
