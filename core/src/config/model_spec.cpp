#include "config/model_spec.h"

#include "common/error.h"

namespace emai {

fs::path ModelSpec::file(std::string_view param_key, std::string_view fallback_name) const {
    const std::string name = get_or<std::string>(params, param_key, std::string(fallback_name));
    if (name.empty()) {
        throw Error(ErrorCode::InvalidArgument, "model '" + id + "': missing parameter '" + std::string(param_key) + "'");
    }
    fs::path p = path_from_utf8(name);
    if (p.is_relative()) p = dir / p;
    if (!fs::exists(p)) {
        throw Error(ErrorCode::NotFound, "model '" + id + "': file not found: " + path_to_utf8(p));
    }
    return p;
}

Json ModelSpec::to_json() const {
    return Json{{"id", id}, {"name", name}, {"role", role}, {"backend", backend}, {"dir", path_to_utf8(dir)},
                {"params", params}};
}

ModelSpec load_model_spec(const Json& ref, std::string_view expected_role) {
    Json obj;
    fs::path dir;
    if (ref.is_string()) {
        dir = path_from_utf8(ref.get<std::string>());
        const fs::path manifest = dir / "model.json";
        if (!fs::exists(manifest)) {
            throw Error(ErrorCode::NotFound, "no model.json in model folder: " + path_to_utf8(dir));
        }
        obj = parse_json(read_text_file(manifest), path_to_utf8(manifest));
    } else if (ref.is_object()) {
        obj = ref;
        const std::string d = get_or<std::string>(obj, "dir", "");
        if (!d.empty()) dir = path_from_utf8(d);
    } else {
        throw Error(ErrorCode::InvalidArgument, "model reference must be a folder path or an object");
    }

    ModelSpec spec;
    spec.backend = get_or<std::string>(obj, "backend", "");
    if (spec.backend.empty()) throw Error(ErrorCode::InvalidArgument, "model spec is missing 'backend'");
    spec.id = get_or<std::string>(obj, "id", spec.backend);
    spec.name = get_or<std::string>(obj, "name", spec.id);
    spec.role = get_or<std::string>(obj, "role", std::string(expected_role));
    spec.params = get_or<Json>(obj, "params", Json::object());
    spec.dir = dir;
    if (!expected_role.empty() && spec.role != expected_role) {
        throw Error(ErrorCode::InvalidArgument, "model '" + spec.id + "' has role '" + spec.role +
                                                    "' but is configured as " + std::string(expected_role));
    }
    return spec;
}

}  // namespace emai

namespace emai {

fs::path resolve_model_file(const ModelSpec& spec, std::string_view name) {
    if (name.empty()) throw Error(ErrorCode::InvalidArgument, "model '" + spec.id + "': empty file name");
    fs::path p = path_from_utf8(name);
    if (p.is_relative()) p = spec.dir / p;
    if (!fs::exists(p)) throw Error(ErrorCode::NotFound, "model '" + spec.id + "': file not found: " + path_to_utf8(p));
    return p;
}

}  // namespace emai
