#include "embed/onnx_external.h"

#include <cstring>
#include <fstream>
#include <optional>
#include <vector>

#if !defined(_WIN32)
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

#include "common/log.h"

namespace emai {
namespace {

// ---- read-only view of a file (memory-mapped where possible) ----------------------------

class MappedFile {
public:
    explicit MappedFile(const fs::path& path) {
#if !defined(_WIN32)
        const int fd = ::open(path.c_str(), O_RDONLY);
        if (fd < 0) return;
        struct stat st {};
        if (::fstat(fd, &st) == 0 && st.st_size > 0) {
            void* p = ::mmap(nullptr, static_cast<size_t>(st.st_size), PROT_READ, MAP_PRIVATE, fd, 0);
            if (p != MAP_FAILED) {
                data_ = static_cast<const uint8_t*>(p);
                size_ = static_cast<size_t>(st.st_size);
                ::madvise(p, size_, MADV_SEQUENTIAL);
            }
        }
        ::close(fd);
#else
        std::ifstream in(path, std::ios::binary);
        buffer_.assign(std::istreambuf_iterator<char>(in), {});
        data_ = reinterpret_cast<const uint8_t*>(buffer_.data());
        size_ = buffer_.size();
#endif
    }
    ~MappedFile() {
#if !defined(_WIN32)
        if (data_) ::munmap(const_cast<uint8_t*>(data_), size_);
#endif
    }
    MappedFile(const MappedFile&) = delete;
    MappedFile& operator=(const MappedFile&) = delete;

    const uint8_t* data() const { return data_; }
    size_t size() const { return size_; }

private:
    const uint8_t* data_ = nullptr;
    size_t size_ = 0;
#if defined(_WIN32)
    std::vector<char> buffer_;
#endif
};

// ---- protobuf wire format ----------------------------------------------------------------

enum Wire : uint32_t { kVarint = 0, kFixed64 = 1, kBytes = 2, kFixed32 = 5 };

struct Field {
    uint32_t number = 0;
    uint32_t wire = 0;
    const uint8_t* begin = nullptr;  // start of the tag (the whole field is [begin, end))
    const uint8_t* end = nullptr;
    const uint8_t* payload = nullptr;  // bytes fields: the value; varints: the value bytes
    size_t length = 0;
    uint64_t value = 0;  // varint value
};

std::optional<uint64_t> read_varint(const uint8_t*& p, const uint8_t* end) {
    uint64_t v = 0;
    for (int shift = 0; shift < 64 && p < end; shift += 7) {
        const uint8_t b = *p++;
        v |= static_cast<uint64_t>(b & 0x7f) << shift;
        if (!(b & 0x80)) return v;
    }
    return std::nullopt;
}

// Splits a message into its fields; nullopt on malformed input.
std::optional<std::vector<Field>> fields_of(const uint8_t* p, const uint8_t* end) {
    std::vector<Field> out;
    while (p < end) {
        Field f;
        f.begin = p;
        const auto key = read_varint(p, end);
        if (!key) return std::nullopt;
        f.number = static_cast<uint32_t>(*key >> 3);
        f.wire = static_cast<uint32_t>(*key & 7);
        switch (f.wire) {
            case kVarint: {
                f.payload = p;
                const auto v = read_varint(p, end);
                if (!v) return std::nullopt;
                f.value = *v;
                break;
            }
            case kFixed64:
                if (end - p < 8) return std::nullopt;
                f.payload = p;
                p += 8;
                break;
            case kFixed32:
                if (end - p < 4) return std::nullopt;
                f.payload = p;
                p += 4;
                break;
            case kBytes: {
                const auto len = read_varint(p, end);
                if (!len || static_cast<uint64_t>(end - p) < *len) return std::nullopt;
                f.payload = p;
                f.length = static_cast<size_t>(*len);
                p += f.length;
                break;
            }
            default:
                return std::nullopt;  // groups are not used by ONNX
        }
        f.end = p;
        out.push_back(f);
    }
    return out;
}

void put_varint(std::string& out, uint64_t v) {
    while (v >= 0x80) {
        out.push_back(static_cast<char>((v & 0x7f) | 0x80));
        v >>= 7;
    }
    out.push_back(static_cast<char>(v));
}

void put_bytes(std::string& out, uint32_t number, std::string_view bytes) {
    put_varint(out, (static_cast<uint64_t>(number) << 3) | kBytes);
    put_varint(out, bytes.size());
    out.append(bytes);
}

void put_raw(std::string& out, const Field& f) { out.append(reinterpret_cast<const char*>(f.begin), f.end - f.begin); }

// ONNX field numbers (onnx.proto).
constexpr uint32_t kModelGraph = 7;
constexpr uint32_t kGraphInitializer = 5;
constexpr uint32_t kTensorFloatData = 4, kTensorRawData = 9, kTensorDoubleData = 10;
constexpr uint32_t kTensorExternalData = 13, kTensorDataLocation = 14;
constexpr uint64_t kAlign = 4096;  // page-aligned tensors map cleanly

struct DataFile {
    std::ofstream out;
    uint64_t position = 0;
    std::string location;  // file name, relative to the model

    uint64_t append(const uint8_t* data, size_t n) {
        const uint64_t pad = (kAlign - position % kAlign) % kAlign;
        static const char zeros[kAlign] = {};
        out.write(zeros, static_cast<std::streamsize>(pad));
        const uint64_t offset = position + pad;
        out.write(reinterpret_cast<const char*>(data), static_cast<std::streamsize>(n));
        position = offset + n;
        return offset;
    }
};

std::string entry(std::string_view key, std::string_view value) {
    std::string e;
    put_bytes(e, 1, key);
    put_bytes(e, 2, value);
    return e;
}

// A tensor with its weights moved to `data` (or as it was).
struct TensorResult {
    std::string bytes;
    bool moved = false;
    bool external = false;  // already external data
};

std::optional<TensorResult> rewrite_tensor(const uint8_t* p, size_t n, DataFile* data, int64_t min_bytes) {
    const auto fields = fields_of(p, p + n);
    if (!fields) return std::nullopt;
    TensorResult r;
    const Field* weights = nullptr;
    for (const Field& f : *fields) {
        if (f.number == kTensorDataLocation && f.wire == kVarint && f.value == 1) r.external = true;
        if (f.number == kTensorExternalData) r.external = true;
        const bool packed_float = (f.number == kTensorFloatData || f.number == kTensorDoubleData) && f.wire == kBytes;
        if ((f.number == kTensorRawData || packed_float) && f.wire == kBytes &&
            static_cast<int64_t>(f.length) >= min_bytes) {
            weights = &f;  // packed float/double payloads are the little-endian raw bytes
        }
    }
    if (!data) return r;  // inspecting only: nothing to build
    if (r.external || !weights) {
        r.bytes.assign(reinterpret_cast<const char*>(p), n);
        return r;
    }
    for (const Field& f : *fields) {
        if (&f != weights) put_raw(r.bytes, f);
    }
    const uint64_t offset = data->append(weights->payload, weights->length);
    put_bytes(r.bytes, kTensorExternalData, entry("location", data->location));
    put_bytes(r.bytes, kTensorExternalData, entry("offset", std::to_string(offset)));
    put_bytes(r.bytes, kTensorExternalData, entry("length", std::to_string(weights->length)));
    put_varint(r.bytes, (static_cast<uint64_t>(kTensorDataLocation) << 3) | kVarint);
    put_varint(r.bytes, 1);
    r.moved = true;
    return r;
}

struct Rewrite {
    std::string model;
    int moved = 0;
    bool external = false;
};

// Walks model -> graph -> initializers; with `data` null it only inspects (and copies
// nothing, so looking at a 1 GB model costs no memory).
std::optional<Rewrite> rewrite_model(const MappedFile& file, DataFile* data, int64_t min_bytes) {
    const auto top = fields_of(file.data(), file.data() + file.size());
    if (!top) return std::nullopt;
    Rewrite r;
    for (const Field& f : *top) {
        if (f.number != kModelGraph || f.wire != kBytes) {
            if (data) put_raw(r.model, f);
            continue;
        }
        const auto graph_fields = fields_of(f.payload, f.payload + f.length);
        if (!graph_fields) return std::nullopt;
        std::string graph;
        for (const Field& g : *graph_fields) {
            if (g.number != kGraphInitializer || g.wire != kBytes) {
                if (data) put_raw(graph, g);
                continue;
            }
            const auto t = rewrite_tensor(g.payload, g.length, data, min_bytes);
            if (!t) return std::nullopt;
            r.external |= t->external;
            r.moved += t->moved ? 1 : 0;
            if (data) put_bytes(graph, kGraphInitializer, t->bytes);
        }
        if (data) put_bytes(r.model, kModelGraph, graph);
    }
    return r;
}

}  // namespace

bool onnx_uses_external_data(const fs::path& model) {
    const MappedFile file(model);
    if (!file.data()) return false;
    const auto r = rewrite_model(file, nullptr, 1024);
    return r && r->external;
}

bool externalize_onnx_weights(const fs::path& model, int64_t min_tensor_bytes, std::string* why) {
    auto fail = [&](const std::string& reason) {
        if (why) *why = reason;
        return false;
    };
    const fs::path data_path = fs::path(model).concat(".weights");
    const fs::path data_tmp = fs::path(data_path).concat(".tmp");
    const fs::path model_tmp = fs::path(model).concat(".tmp");
    std::optional<Rewrite> result;
    {
        const MappedFile file(model);
        if (!file.data()) return fail("cannot read " + path_to_utf8(model));
        if (const auto probe = rewrite_model(file, nullptr, min_tensor_bytes); !probe) {
            return fail("not an ONNX model");
        } else if (probe->external) {
            return fail("already uses external data");
        }
        DataFile data;
        data.location = path_to_utf8(data_path.filename());
        data.out.open(data_tmp, std::ios::binary | std::ios::trunc);
        if (!data.out) return fail("cannot write " + path_to_utf8(data_tmp));
        result = rewrite_model(file, &data, min_tensor_bytes);
        data.out.close();
        if (!result || !data.out) {
            std::error_code ec;
            fs::remove(data_tmp, ec);
            return fail(result ? "cannot write the weights file" : "malformed model");
        }
        if (result->moved == 0) {
            std::error_code ec;
            fs::remove(data_tmp, ec);
            return fail("no weights to move");
        }
        std::ofstream out(model_tmp, std::ios::binary | std::ios::trunc);
        out.write(result->model.data(), static_cast<std::streamsize>(result->model.size()));
        if (!out) return fail("cannot write " + path_to_utf8(model_tmp));
    }  // unmap before replacing the file
    std::error_code ec;
    fs::rename(data_tmp, data_path, ec);
    if (!ec) fs::rename(model_tmp, model, ec);
    if (ec) return fail("cannot replace the model: " + ec.message());
    log_info("moved {} weight tensors of {} to {} (memory-mapped from now on)", result->moved,
             path_to_utf8(model.filename()), path_to_utf8(data_path.filename()));
    return true;
}

}  // namespace emai
