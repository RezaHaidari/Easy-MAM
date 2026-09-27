#include <doctest/doctest.h>

#include <cmath>
#include <string>
#include <thread>
#include <vector>

#include "common/fp16.h"
#include "common/image.h"
#include "common/log.h"
#include "common/strings.h"
#include "index/fingerprint.h"
#include "index/video_index.h"

using namespace emai;

TEST_CASE("fp16 round trip keeps embedding precision") {
    for (float v : {0.0f, 1.0f, -1.0f, 0.5f, 0.123456f, -0.0421f, 65504.0f, 1e-5f, -3.75f}) {
        const float back = half_to_float(float_to_half(v));
        CHECK(back == doctest::Approx(v).epsilon(1e-3));
    }
    CHECK(std::isinf(half_to_float(float_to_half(1e6f))));
}

TEST_CASE("resize keeps a flat colour flat and handles downscale") {
    ImageRGB8 img(64, 32);
    for (size_t i = 0; i < img.pixels.size(); i += 3) {
        img.pixels[i] = 200;
        img.pixels[i + 1] = 100;
        img.pixels[i + 2] = 50;
    }
    const ImageRGB8 small = resize(img, 7, 5);
    CHECK(small.width == 7);
    CHECK(small.height == 5);
    for (size_t i = 0; i < small.pixels.size(); i += 3) {
        CHECK(small.pixels[i] == 200);
        CHECK(small.pixels[i + 1] == 100);
        CHECK(small.pixels[i + 2] == 50);
    }
    const auto sz = fit_size(1920, 1080, 512);
    CHECK(sz[0] == 512);
    CHECK(sz[1] == 288);
    const ImageRGB8 sq = resize_shortest_center_crop(img, 16);
    CHECK(sq.width == 16);
    CHECK(sq.height == 16);
}

TEST_CASE("rotation by quarter turns") {
    ImageRGB8 img(3, 2);
    img.at(0, 0)[0] = 1;  // top-left marker
    const ImageRGB8 r = rotate_quarter_turns(img, 1);
    CHECK(r.width == 2);
    CHECK(r.height == 3);
    CHECK(r.at(1, 0)[0] == 1);  // top-left moves to top-right after 90 degrees clockwise
    CHECK(rotate_quarter_turns(rotate_quarter_turns(img, 2), 2).pixels == img.pixels);
}

TEST_CASE("string helpers") {
    CHECK(apply_prompt_template("a photo of {}.", "a dog") == "a photo of a dog.");
    CHECK(apply_prompt_template("no placeholder", "x") == "x");
    CHECK(render_template("{{a}} and {{b}} and {{a}}", {{"a", "1"}, {"b", "2"}}) == "1 and 2 and 1");
    CHECK(format_timestamp(75.25) == "01:15.3");
    CHECK(format_timestamp(3725.0) == "1:02:05.0");
    CHECK(trim("  hi \n") == "hi");
}

TEST_CASE("keys and hashes are stable and filesystem safe") {
    CHECK(sanitize_key("siglip2/base:224") == "siglip2_base_224");
    CHECK(short_hash("abc") == short_hash("abc"));
    CHECK(short_hash("abc") != short_hash("abd"));
}

TEST_CASE("jpeg encoding produces a JPEG stream") {
    ImageRGB8 img(8, 8);
    const std::string jpg = encode_jpeg(img);
    REQUIRE(jpg.size() > 4);
    CHECK(static_cast<unsigned char>(jpg[0]) == 0xFF);
    CHECK(static_cast<unsigned char>(jpg[1]) == 0xD8);
}

TEST_CASE("a log tap sees only its own thread's messages, and nests") {
    const LogLevel saved = Log::level();
    Log::set_level(LogLevel::Info);
    Log::set_sink([](LogLevel, std::string_view) {});
    std::vector<std::string> outer, inner;
    {
        const ScopedLogTap tap([&](LogLevel, std::string_view m) { outer.emplace_back(m); });
        log_info("one");
        std::thread([] { log_info("other thread"); }).join();
        {
            const ScopedLogTap nested([&](LogLevel level, std::string_view m) {
                inner.push_back(std::string(to_string(level)) + ":" + std::string(m));
            });
            log_warn("two");
        }
        log_debug("hidden below the level");
        log_error("three");
    }
    log_info("after");
    CHECK(outer == std::vector<std::string>{"one", "three"});
    CHECK(inner == std::vector<std::string>{"warn:two"});
    Log::set_sink(nullptr);
    Log::set_level(saved);
}
