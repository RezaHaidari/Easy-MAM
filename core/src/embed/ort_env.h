#pragma once

#include <functional>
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

// Runs one representative inference on a session (used to time providers).
using OrtProbe = std::function<void(Ort::Session&)>;

// Create a session trying the configured providers in order (see RuntimeOptions),
// falling back to the next one on failure and finally to CPU.
//
// With "auto" and a `probe`, the first load of a model file times every available
// provider and remembers the fastest (per file, size, date and ORT version): an
// accelerator is not always faster, e.g. CoreML splits some graphs into dozens of
// pieces and ends up slower than the CPU. Later loads use the remembered choice.
OrtSessionHandle create_ort_session(const fs::path& model, const RuntimeOptions& runtime,
                                    const OrtProbe& probe = {});

// Names of a session's inputs/outputs.
std::vector<std::string> ort_input_names(Ort::Session& session);
std::vector<std::string> ort_output_names(Ort::Session& session);

}  // namespace emai
