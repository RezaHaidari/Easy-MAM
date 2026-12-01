// Free-form generation and transcription (emai_generate, emai_transcribe).
//
// The "models" suite runs only when real models are given (skipped otherwise):
//   EMAI_TEST_LLM=<llama_mtmd model folder>  EMAI_TEST_WHISPER=<whisper model folder>  emai_tests -ts=models
// Speech uses whisper.cpp's own sample (samples/jfk.wav).

#include <doctest/doctest.h>

#include <cctype>
#include <chrono>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "common/error.h"
#include "common/fs.h"
#include "config/json_util.h"
#include "emai/emai.h"
#include "generate/generate_text.h"

using emai::Json;

namespace {

Json take(char* s) {
    REQUIRE(s != nullptr);
    Json j = Json::parse(s);
    emai_string_free(s);
    return j;
}

struct Events {
    std::mutex m;
    std::condition_variable cv;
    std::vector<Json> all;
    std::string streamed;
    bool finished = false;
    bool cancel_on_text = false;
    emai_engine* engine = nullptr;

    static void callback(emai_job_id job, char* json, void* user) {
        auto* self = static_cast<Events*>(user);
        Json e = Json::parse(json);
        emai_string_free(json);
        std::lock_guard lock(self->m);
        const std::string type = e.value("type", "");
        if (type == "text") {
            self->streamed += e.value("text", "");
            if (self->cancel_on_text) emai_job_cancel(self->engine, job);
        }
        self->all.push_back(std::move(e));
        if (type == "done" || type == "error" || type == "cancelled") {
            self->finished = true;
            self->cv.notify_all();
        }
    }
    const Json& wait(std::chrono::seconds timeout = std::chrono::seconds(300)) {
        std::unique_lock lock(m);
        REQUIRE(cv.wait_for(lock, timeout, [&] { return finished; }));
        return all.back();
    }
};

// Destroyed even when a REQUIRE fails (Metal asserts at exit while GPU buffers are alive).
using EnginePtr = std::unique_ptr<emai_engine, decltype(&emai_engine_destroy)>;

EnginePtr make_engine(Json models = Json::object()) {
    Json config{{"cache_dir", emai::path_to_utf8(emai::fs::temp_directory_path() / "emai-generate-test")},
                {"log_level", "warn"},
                {"models", models}};
    char* error = nullptr;
    emai_engine* engine = emai_engine_create(config.dump().c_str(), &error);
    if (error) emai_string_free(error);
    REQUIRE(engine != nullptr);
    return EnginePtr(engine, &emai_engine_destroy);
}

const char* env(const char* name) {
    const char* v = std::getenv(name);
    return v && *v ? v : nullptr;
}

// 16-bit PCM WAV (mono, 16 kHz) as floats.
std::vector<float> read_wav16(const emai::fs::path& file) {
    const std::string bytes = emai::read_binary_file(file);
    size_t pos = 12;
    while (pos + 8 <= bytes.size()) {
        uint32_t size = 0;
        std::memcpy(&size, bytes.data() + pos + 4, 4);
        if (bytes.compare(pos, 4, "data") == 0) {
            std::vector<float> out(std::min<size_t>(size, bytes.size() - pos - 8) / 2);
            for (size_t i = 0; i < out.size(); ++i) {
                int16_t v = 0;
                std::memcpy(&v, bytes.data() + pos + 8 + i * 2, 2);
                out[i] = static_cast<float>(v) / 32768.0f;
            }
            return out;
        }
        pos += 8 + size;
    }
    return {};
}

}  // namespace

TEST_CASE("generate: request parsing") {
    const auto g = emai::parse_generate_request(Json{{"prompt", "hi"},
                                                     {"system", "be brief"},
                                                     {"history", {{{"role", "user"}, {"content", "a"}},
                                                                  {{"role", "assistant"}, {"content", "b"}}}},
                                                     {"temperature", 0},
                                                     {"max_tokens", 64},
                                                     {"json", true}});
    CHECK(g.prompt == "hi");
    CHECK(g.system == "be brief");
    REQUIRE(g.history.size() == 2);
    CHECK(g.history[1].role == "assistant");
    CHECK(g.temperature == 0.0f);
    CHECK(g.max_tokens == 64);
    CHECK(g.grammar == emai::json_any_grammar());
    CHECK_THROWS_AS(emai::parse_generate_request(Json{{"system", "x"}}), emai::Error);
    CHECK_THROWS_AS(emai::parse_generate_request(Json{{"prompt", "x"}, {"history", {{{"role", "system"}}}}}),
                    emai::Error);
}

TEST_CASE("generate: JSON Schema to grammar") {
    const Json schema = Json::parse(R"({"type": "object", "properties": {
        "tags": {"type": "array", "maxItems": 12, "items": {"type": "string", "maxLength": 40}},
        "mood": {"enum": ["calm", "tense"]},
        "count": {"type": "integer"},
        "note": {"type": ["string", "null"]}}, "required": ["tags"]})");
    const std::string g = emai::json_schema_grammar(schema);
    CHECK(g.starts_with("root ::= r"));
    CHECK(g.find(R"("\"tags\"")") != std::string::npos);
    CHECK(g.find("char{0,40}") != std::string::npos);
    CHECK(g.find("){0,11}") != std::string::npos);
    CHECK(g.find(R"("\"calm\"" | "\"tense\"")") != std::string::npos);
    CHECK(g.find("integer ::=") != std::string::npos);
    // A one-item list has no repetition at all.
    CHECK(emai::json_schema_grammar(Json::parse(R"({"type": "array", "items": {"type": "number"}, "maxItems": 1})"))
              .find("{0,0}") == std::string::npos);
    CHECK_THROWS_AS(emai::json_schema_grammar(Json::parse(R"({"type": "tuple"})")), emai::Error);
    CHECK_THROWS_AS(emai::json_schema_grammar(Json::parse(R"({"enum": []})")), emai::Error);
}

TEST_CASE("generate: UTF-8 pieces are only handed on complete") {
    emai::Utf8Joiner j;
    const std::string text = "a\xC3\xA7\xE2\x82\xAC\xF0\x9F\x98\x80z";  // a ç € 😀 z
    std::string out;
    for (char c : text) out += j.feed(std::string_view(&c, 1));
    out += j.flush();
    CHECK(out == text);
    emai::Utf8Joiner k;
    CHECK(k.feed("ab\xE2\x82") == "ab");
    CHECK(k.feed("\xAC!") == "\xE2\x82\xAC!");
}

TEST_CASE("generate: a leading reasoning block is hidden") {
    auto run = [](std::vector<std::string> pieces) {
        emai::ReasoningFilter f;
        std::string out;
        for (const auto& p : pieces) out += f.feed(p);
        return out + f.flush();
    };
    CHECK(run({"<thi", "nk>\nlet me ", "think</th", "ink>\n\n", "Hello", " there"}) == "Hello there");
    CHECK(run({"\n", "Hello", " <think>not hidden</think>"}) == "Hello <think>not hidden</think>");
    CHECK(run({"<th"}) == "<th");                      // a stream that ends early keeps its text
    CHECK(run({"<think>never closed"}).empty());       // reasoning only: no answer
    CHECK(run({"<think>\n\n</think>\n\n", "Answer"}) == "Answer");
}

TEST_CASE("C API: assistant without models") {
    CHECK(emai_generate(nullptr, "{}", nullptr, nullptr) == -1);
    CHECK(emai_transcribe(nullptr, "{}", nullptr, 0, nullptr, nullptr) == -1);
    const EnginePtr owner = make_engine();
    emai_engine* engine = owner.get();

    const Json info = take(emai_assist_info(engine));
    CHECK(info["ok"] == true);
    CHECK(info["generate"].is_null());
    CHECK(info["transcribe"].is_null());

    {
        Events ev;
        CHECK(emai_generate(engine, R"({"prompt": "hi"})", Events::callback, &ev) > 0);
        const Json& last = ev.wait();
        CHECK(last["type"] == "error");
        CHECK(last["code"] == "unsupported");
    }
    {
        Events ev;
        emai_generate(engine, R"({"system": "no prompt"})", Events::callback, &ev);
        CHECK(ev.wait()["code"] == "invalid_argument");
    }
    {
        Events ev;
        emai_generate(engine, "not json", Events::callback, &ev);
        CHECK(ev.wait()["type"] == "error");
    }
    {
        Events ev;
        const std::vector<float> silence(1600, 0.0f);
        emai_transcribe(engine, "{}", silence.data(), static_cast<int64_t>(silence.size()), Events::callback, &ev);
        CHECK(ev.wait()["code"] == "unsupported");
    }
    {
        Events ev;
        emai_transcribe(engine, "{}", nullptr, 0, Events::callback, &ev);
        CHECK(ev.wait()["code"] == "invalid_argument");
    }
}

TEST_CASE("C API: assistant info reads the configured models" * doctest::test_suite("models")) {
    const char* llm = env("EMAI_TEST_LLM");
    const char* whisper = env("EMAI_TEST_WHISPER");
    if (!llm && !whisper) {
        MESSAGE("skipped: set EMAI_TEST_LLM and/or EMAI_TEST_WHISPER");
        return;
    }
    const EnginePtr owner = make_engine({{"verifier", llm ? Json(llm) : Json()}, {"transcriber", whisper ? Json(whisper) : Json()}});
    emai_engine* engine = owner.get();
    const Json info = take(emai_assist_info(engine));
    CHECK(info["generate"].is_null() == !llm);
    CHECK(info["transcribe"].is_null() == !whisper);
    if (llm) CHECK(info["generate"]["vision"] == true);
}

TEST_CASE("C API: generate with a real model" * doctest::test_suite("models")) {
    const char* llm = env("EMAI_TEST_LLM");
    if (!llm) {
        MESSAGE("skipped: set EMAI_TEST_LLM to a llama_mtmd model folder");
        return;
    }
    const EnginePtr owner = make_engine({{"verifier", llm}});
    emai_engine* engine = owner.get();

    SUBCASE("streams the answer") {
        Events ev;
        emai_generate(engine,
                      Json{{"system", "You answer in as few words as possible."},
                           {"prompt", "What is the capital of France? Answer with the city name only."},
                           {"temperature", 0},
                           {"max_tokens", 24}}
                          .dump()
                          .c_str(),
                      Events::callback, &ev);
        const Json& last = ev.wait();
        REQUIRE_MESSAGE(last["type"] == "done", last.dump());
        const Json& result = last["result"];
        CHECK(result["text"] == ev.streamed);
        CHECK(result["tokens"].get<int>() > 0);
        CHECK(result["prompt_tokens"].get<int>() > 0);
        CHECK(result["text"].get<std::string>().find("Paris") != std::string::npos);
    }

    SUBCASE("follows a JSON Schema") {
        Events ev;
        const Json schema = Json::parse(
            R"({"type": "object", "properties": {"tags": {"type": "array", "maxItems": 4, "items": {"type": "string", "maxLength": 30}}}})");
        emai_generate(engine,
                      Json{{"system", "You suggest search tags for a news clip."},
                           {"prompt", "The mayor of Istanbul opened a new metro line on Monday."},
                           {"schema", schema},
                           {"temperature", 0},
                           {"max_tokens", 120}}
                          .dump()
                          .c_str(),
                      Events::callback, &ev);
        const Json& last = ev.wait();
        REQUIRE_MESSAGE(last["type"] == "done", last.dump());
        const Json answer = Json::parse(last["result"]["text"].get<std::string>());
        REQUIRE(answer["tags"].is_array());
        CHECK(answer["tags"].size() <= 4);
    }

    SUBCASE("sees an image") {
        // White, with a red square and a green rectangle.
        const auto image = emai::fs::path(EMAI_FIXTURES_DIR) / "shapes.png";
        if (!emai::fs::exists(image)) {
            MESSAGE("skipped: no fixtures (run make_fixtures)");
            return;
        }
        Events ev;
        emai_generate(engine,
                      Json{{"prompt", "Name the colors of the shapes in this image."},
                           {"image", emai::path_to_utf8(image)},
                           {"temperature", 0},
                           {"max_tokens", 24}}
                          .dump()
                          .c_str(),
                      Events::callback, &ev);
        const Json& last = ev.wait();
        REQUIRE_MESSAGE(last["type"] == "done", last.dump());
        std::string text = last["result"]["text"].get<std::string>();
        for (char& c : text) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
        CHECK_MESSAGE((text.find("red") != std::string::npos || text.find("green") != std::string::npos), text);
    }

    SUBCASE("can be cancelled while streaming") {
        Events ev;
        ev.engine = engine;
        ev.cancel_on_text = true;
        emai_generate(engine, R"({"prompt": "Count from 1 to 200, one number per line.", "max_tokens": 900})",
                      Events::callback, &ev);
        CHECK(ev.wait()["type"] == "cancelled");
    }
}

TEST_CASE("C API: transcribe with a real model" * doctest::test_suite("models")) {
    const char* whisper = env("EMAI_TEST_WHISPER");
    const auto jfk = emai::fs::path(EMAI_WHISPER_SAMPLES) / "jfk.wav";
    if (!whisper || !emai::fs::exists(jfk)) {
        MESSAGE("skipped: set EMAI_TEST_WHISPER to a whisper model folder");
        return;
    }
    const EnginePtr owner = make_engine({{"transcriber", whisper}});
    emai_engine* engine = owner.get();
    auto check = [](const Json& last) {
        REQUIRE_MESSAGE(last["type"] == "done", last.dump());
        const Json& r = last["result"];
        CHECK(r["language"] == "en");
        CHECK(r["duration_sec"].get<double>() == doctest::Approx(11.0).epsilon(0.05));
        REQUIRE(!r["segments"].empty());
        std::string all;
        for (const Json& s : r["segments"]) {
            CHECK(s["end"].get<double>() >= s["start"].get<double>());
            all += s["text"].get<std::string>() + " ";
        }
        CHECK(all.find("ask not what your country can do for you") != std::string::npos);
    };

    SUBCASE("from samples") {
        const std::vector<float> pcm = read_wav16(jfk);
        REQUIRE(pcm.size() > 16000);
        Events ev;
        emai_transcribe(engine, R"({"language": "auto"})", pcm.data(), static_cast<int64_t>(pcm.size()),
                        Events::callback, &ev);
        check(ev.wait());
    }
    SUBCASE("from a file") {
        Events ev;
        emai_transcribe(engine, Json{{"audio", emai::path_to_utf8(jfk)}}.dump().c_str(), nullptr, 0, Events::callback,
                        &ev);
        check(ev.wait());
    }
}
