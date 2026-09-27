#pragma once

#include <memory>
#include <string>
#include <vector>

#include <onnxruntime_cxx_api.h>

#include "common/fs.h"
#include "config/engine_config.h"

namespace emai {

// Process-wide ONNX Runtime environment.
Ort::Env& ort_env();

// Execution providers compiled into the loaded ONNX Runtime library.
std::vector<std::string> ort_available_providers();

struct OrtSessionHandle {
    std::unique_ptr<Ort::Session> session;
    std::string provider;  // the provider that was actually used
};

// Create a session trying the configured providers in order (see RuntimeOptions),
// falling back to the next one on failure and finally to CPU.
OrtSessionHandle create_ort_session(const fs::path& model, const RuntimeOptions& runtime);

// Names of a session's inputs/outputs.
std::vector<std::string> ort_input_names(Ort::Session& session);
std::vector<std::string> ort_output_names(Ort::Session& session);

}  // namespace emai
