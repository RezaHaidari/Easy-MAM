#include <doctest/doctest.h>

#include <algorithm>

#include "common/error.h"
#include "registry/registry.h"

using namespace emai;

namespace {
bool has(const std::vector<BackendInfo>& list, const std::string& kind, const std::string& id) {
    return std::any_of(list.begin(), list.end(), [&](const BackendInfo& b) { return b.kind == kind && b.id == id; });
}

class NoCuts final : public IShotDetector {
public:
    StreamSpec input_spec() const override { return {}; }
    void begin(const VideoInfo&) override {}
    void push(const Frame&) override {}
    std::vector<double> finish() override { return {}; }
};
}  // namespace

TEST_CASE("builtin backends are registered") {
    const auto reg = BackendRegistry::with_builtins();
    const auto list = reg.list();
    CHECK(has(list, "decoder", "ffmpeg"));
    CHECK(has(list, "shot_detector", "histogram"));
    CHECK(has(list, "shot_detector", "transnetv2_onnx"));
    CHECK(has(list, "frame_encoder", "onnx_clip"));
    CHECK(has(list, "tokenizer", "clip_bpe"));
    CHECK(has(list, "verifier", "none"));
#if EMAI_WITH_SENTENCEPIECE
    CHECK(has(list, "tokenizer", "sentencepiece"));
#endif
#if EMAI_WITH_LLAMA
    CHECK(has(list, "verifier", "llama_mtmd"));
#endif
}

TEST_CASE("unknown backends fail with the list of alternatives") {
    const auto reg = BackendRegistry::with_builtins();
    ModelSpec spec;
    spec.backend = "does_not_exist";
    try {
        reg.create_shot_detector(spec, {});
        FAIL("expected an error");
    } catch (const Error& e) {
        CHECK(e.code() == ErrorCode::Unsupported);
        CHECK(std::string(e.what()).find("histogram") != std::string::npos);
    }
    spec.backend = "none";
    CHECK(reg.create_verifier(spec, {}) == nullptr);
}

TEST_CASE("custom backends plug in without touching the core") {
    auto reg = BackendRegistry::with_builtins();
    reg.add_shot_detector("no_cuts", "test", [](const ModelSpec&, const RuntimeOptions&) {
        return std::make_unique<NoCuts>();
    });
    ModelSpec spec;
    spec.backend = "no_cuts";
    CHECK(reg.create_shot_detector(spec, {})->finish().empty());
}
