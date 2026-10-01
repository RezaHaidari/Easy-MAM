#pragma once

#include <cstdint>
#include <string>

#include "common/fs.h"

namespace emai {

// Moves the weights of an ONNX model out of the graph file into a sibling data file
// ("<model>.weights"), rewriting the model in place to reference it (ONNX external data).
// ONNX Runtime then memory-maps the weights instead of copying them into the process:
// file-backed pages do not count against iOS's per-app memory limit, so a 1 GB text
// encoder loads within a phone's budget. Results are bit-identical.
//
// Streams: the source is read memory-mapped and each tensor is copied straight to the
// data file, so the rewrite itself needs little memory. Only initializers of at least
// `min_tensor_bytes` stored as raw_data (or packed float/double) are moved. Models that
// already use external data are left alone. Returns true when the file was rewritten.
bool externalize_onnx_weights(const fs::path& model, int64_t min_tensor_bytes = 1024, std::string* why = nullptr);

// True when `model` stores any initializer as external data (or has nothing worth moving).
bool onnx_uses_external_data(const fs::path& model);

}  // namespace emai
