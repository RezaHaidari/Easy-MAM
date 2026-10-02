#include <doctest/doctest.h>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "common/fs.h"
#include "config/json_util.h"
#include "emai/emai.h"

using emai::Json;

namespace {

Json take(char* s) {
    REQUIRE(s != nullptr);
    Json j = Json::parse(s);
    emai_string_free(s);
    return j;
}

struct EventLog {
    std::mutex m;
    std::condition_variable cv;
    std::vector<Json> events;
    bool finished = false;

    static void callback(emai_job_id, char* json, void* user) {
        auto* self = static_cast<EventLog*>(user);
        Json e = Json::parse(json);
        emai_string_free(json);
        std::lock_guard lock(self->m);
        const std::string type = e.value("type", "");
        self->events.push_back(std::move(e));
        if (type == "done" || type == "error" || type == "cancelled") {
            self->finished = true;
            self->cv.notify_all();
        }
    }
    bool wait(std::chrono::seconds timeout = std::chrono::seconds(60)) {
        std::unique_lock lock(m);
        return cv.wait_for(lock, timeout, [&] { return finished; });
    }
};

std::string test_config() {
    const auto cache = emai::fs::temp_directory_path() / "emai-capi-test";
    return Json{{"cache_dir", emai::path_to_utf8(cache)}}.dump();
}

}  // namespace

TEST_CASE("C API: version and error envelopes") {
    CHECK(emai_abi_version() == EMAI_ABI_VERSION);
    const Json v = take(emai_version_info());
    CHECK(v.contains("emai"));
    CHECK(v.contains("onnxruntime"));

    char* err = nullptr;
    CHECK(emai_engine_create("{not json", &err) == nullptr);
    const Json e = take(err);
    CHECK(e["ok"] == false);
    CHECK(e["error"]["code"] == "invalid_argument");

    CHECK(emai_engine_create("{}", nullptr) == nullptr);  // cache_dir is required
}

TEST_CASE("C API: engine lifecycle, sync calls and job errors") {
    char* err = nullptr;
    emai_engine* engine = emai_engine_create(test_config().c_str(), &err);
    REQUIRE(engine != nullptr);
    CHECK(err == nullptr);

    const Json backends = take(emai_list_backends(engine));
    CHECK(backends["ok"] == true);
    CHECK(backends["backends"].size() >= 5);

    const Json probe = take(emai_probe_video(engine, "/definitely/missing.mp4"));
    CHECK(probe["ok"] == false);

    // A malformed request becomes the job's error event.
    EventLog log;
    const emai_job_id job = emai_index_video(engine, "{broken", &EventLog::callback, &log);
    CHECK(job > 0);
    REQUIRE(log.wait());
    CHECK(log.events.back()["type"] == "error");

    // No encoder configured: indexing fails with a clear message.
    EventLog log2;
    emai_index_video(engine, R"({"video": "/missing.mp4"})", &EventLog::callback, &log2);
    REQUIRE(log2.wait());
    CHECK(log2.events.back()["type"] == "error");

    CHECK(emai_job_cancel(engine, 999999) == 0);
    const Json reconf = take(emai_engine_reconfigure(engine, test_config().c_str()));
    CHECK(reconf["ok"] == true);
    emai_engine_destroy(engine);
    CHECK(emai_index_video(nullptr, "{}", nullptr, nullptr) == -1);
}

TEST_CASE("C API: media keys and forgetting cached data") {
    const auto cache = emai::fs::temp_directory_path() / "emai-capi-keys";
    emai::fs::remove_all(cache);
    emai_engine* engine = emai_engine_create(Json{{"cache_dir", emai::path_to_utf8(cache)}}.dump().c_str(), nullptr);
    REQUIRE(engine != nullptr);

    const auto file = emai::fs::temp_directory_path() / "emai-capi-keys.bin";
    emai::write_file_atomic(file, std::string(3 << 20, 'x'));
    const Json key = take(emai_media_key(engine, Json{{"video", emai::path_to_utf8(file)}}.dump().c_str()));
    REQUIRE(key["ok"] == true);
    const std::string k = key["key"];
    CHECK(k.size() == 16);
    CHECK(take(emai_media_key(engine, R"({"video": "/definitely/missing.mp4"})"))["ok"] == false);

    // With a key, the file is not needed: nothing cached yet for a path that does not exist.
    const Json none = take(emai_get_analysis(engine, R"({"video": "/missing.mp4", "key": "ph-123"})"));
    CHECK(none["ok"] == true);
    CHECK(none["analysis"].is_null());
    CHECK(take(emai_get_analysis(engine, R"({"video": "/missing.mp4", "key": "../x"})"))["ok"] == false);

    emai::fs::create_directories(cache / k / "enc-x");
    emai::write_file_atomic(cache / k / "video.json", "{}");
    const std::string forget = Json{{"key", k}}.dump();
    CHECK(take(emai_forget(engine, forget.c_str()))["removed"] == true);
    CHECK_FALSE(emai::fs::exists(cache / k));
    CHECK(take(emai_forget(engine, forget.c_str()))["removed"] == false);
    CHECK(take(emai_forget(engine, R"({"key": ".."})"))["ok"] == false);
    CHECK(emai::fs::exists(cache));

    emai_engine_destroy(engine);
    emai::fs::remove(file);
}
