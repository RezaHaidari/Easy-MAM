#include <doctest/doctest.h>

#include <cmath>

#include "common/fp16.h"
#include "index/search_index.h"
#include "index/video_index.h"
#include "scoring/concept_scorer.h"

using namespace emai;

namespace {

Matrix unit_rows(const std::vector<std::vector<float>>& r) {
    Matrix m;
    for (const auto& v : r) {
        m.cols = static_cast<int>(v.size());
        m.data.insert(m.data.end(), v.begin(), v.end());
        ++m.rows;
    }
    l2_normalize_rows(m);
    return m;
}

// Embeddings as stored (half precision), back as floats.
Matrix halved(Matrix m) {
    for (float& v : m.data) v = half_to_float(float_to_half(v));
    return m;
}

void write_media(const fs::path& root, const std::string& key, bool image, const Matrix& frames) {
    const VideoStore store(root, key);
    VideoRecord r;
    r.fingerprint = key;
    r.info.path = "/media/" + key + (image ? ".jpg" : ".mp4");
    r.info.is_image = image;
    r.info.duration_sec = image ? 0 : frames.rows;
    store.save_record(r);
    EmbeddingIndex idx;
    idx.encoder_key = "enc";
    idx.fps = 1;
    for (int i = 0; i < frames.rows; ++i) idx.times.push_back(i);
    idx.embeddings = frames;
    store.save_embeddings(idx);
}

struct TempDir {
    fs::path path = fs::temp_directory_path() / ("emai-search-index-" + std::to_string(std::rand()));
    TempDir() { fs::create_directories(path); }
    ~TempDir() {
        std::error_code ec;
        fs::remove_all(path, ec);
    }
};

}  // namespace

TEST_CASE("the search index scores frames exactly as score_frames does") {
    TempDir dir;
    const Matrix frames = unit_rows({{1, 0.2f, 0}, {0.1f, 1, 0.3f}, {0.5f, 0.5f, 0.5f}});
    write_media(dir.path, "v1", false, frames);
    SearchIndex index(1 << 20);
    index.set_root(dir.path);
    const std::lock_guard lock(index.mutex());
    auto media = index.media({"v1", "missing"}, "enc", "shots");
    REQUIRE(media.size() == 1);
    SearchIndex::Media& m = *media[0];
    CHECK(m.indexed);
    CHECK(m.resident);
    CHECK(m.frames() == 3);
    CHECK(m.path == "/media/v1.mp4");

    const std::vector<float> concept_vec = concept_vector(unit_rows({{1, 0.1f, 0.1f}}));
    const Matrix bg = unit_rows({{0, 0, 1}, {0.2f, 1, 0}});
    for (const Calibration::Type type : {Calibration::Type::Sigmoid, Calibration::Type::Softmax, Calibration::Type::Raw}) {
        Calibration cal;
        cal.type = type;
        const auto expected = score_frames(halved(frames), concept_vec, bg, cal);
        for (int pass = 0; pass < 2; ++pass) {  // computed, then from the kept statistics
            const auto got = SearchIndex::score(m, concept_vec, bg, 7 + static_cast<int>(type), cal);
            REQUIRE(got.size() == expected.size());
            for (size_t i = 0; i < got.size(); ++i) CHECK(got[i] == doctest::Approx(expected[i]).epsilon(1e-4));
        }
    }
}

TEST_CASE("the search index follows files written, added and forgotten") {
    TempDir dir;
    write_media(dir.path, "a", true, unit_rows({{1, 0, 0}}));
    SearchIndex index(1 << 20);
    index.set_root(dir.path);
    auto all = [&] {
        const std::lock_guard lock(index.mutex());
        std::vector<std::string> keys;
        for (const auto* m : index.all("enc", "shots")) keys.push_back(m->key + (m->indexed ? "+" : ""));
        std::sort(keys.begin(), keys.end());
        return keys;
    };
    CHECK(all() == std::vector<std::string>{"a+"});

    // New media appear without listing the folder again; changed ones are reloaded.
    write_media(dir.path, "b", true, unit_rows({{0, 1, 0}}));
    CHECK(all() == std::vector<std::string>{"a+", "b+"});
    write_media(dir.path, "a", true, unit_rows({{0, 0, 1}}));
    {
        const std::lock_guard lock(index.mutex());
        const auto m = index.media({"a"}, "enc", "shots");
        REQUIRE(m.size() == 1);
        CHECK(half_to_float(m[0]->rows[2]) == doctest::Approx(1.0f));
    }

    index.forget("b");
    fs::remove_all(dir.path / "b");
    CHECK(all() == std::vector<std::string>{"a+"});

    // Another encoder: not indexed with it.
    const std::lock_guard lock(index.mutex());
    const auto other = index.all("other", "shots");
    REQUIRE(other.size() == 1);
    CHECK_FALSE(other[0]->indexed);
}

TEST_CASE("videos beyond the memory budget are not kept; images always are") {
    TempDir dir;
    write_media(dir.path, "img", true, unit_rows({{1, 0, 0}}));
    write_media(dir.path, "vid", false, unit_rows({{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}));
    SearchIndex index(0);
    index.set_root(dir.path);
    const std::lock_guard lock(index.mutex());
    for (const auto* m : index.all("enc", "shots")) {
        CHECK(m->indexed);
        CHECK(m->resident == m->is_image);
    }
}
