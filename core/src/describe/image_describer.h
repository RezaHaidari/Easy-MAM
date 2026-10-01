#pragma once

#include <string>
#include <string_view>
#include <vector>

#include "common/cancel.h"
#include "describe/scene_describer.h"
#include "segment/segmenter.h"

namespace emai {

// An object the vision-language model found in a still image.
struct DetectedObject {
    std::string label;                  // short noun phrase ("red sports car", "Lay's chip bag")
    std::vector<std::string> keywords;  // extra search words
    Box box;                            // normalized
};

struct ImageDescription {
    SceneDescription scene;               // the full description (same fields as a video scene)
    std::vector<DetectedObject> objects;  // empty when objects were not requested
};

struct ImageDescribeRequest {
    VerifyFrame image;
    std::string prompt_template;  // the description question
    std::string locate_template;  // the object question ({{max_objects}}); empty = no objects
    bool with_objects = true;
    int max_objects = 40;
    int image_max_side = 896;  // images get more detail than video frames
};

// Describes a still image and locates its objects (with boxes for segmentation).
class IImageDescriber {
public:
    virtual ~IImageDescriber() = default;
    virtual ImageDescription describe_image(const ImageDescribeRequest& request, const CancelToken& cancel) = 0;
    // See ISceneDescriber::reports_safety().
    virtual bool reports_safety() const { return true; }
};

// Fills {{max_objects}}, {{width}} and {{height}} of `tmpl`.
std::string render_image_prompt(const ImageDescribeRequest& request, const std::string& tmpl);
// Grammar of Qwen-VL's grounding answer: [{"bbox_2d": [x0, y0, x1, y1], "label": str}, ...]
// with 0..1000 box coordinates, 1 to `max_objects` entries (an empty list is too easy an
// answer for greedy decoding; a photo nearly always has something to find).
std::string locate_objects_json_grammar(int max_objects);
// Parses that answer; boxes are clamped and normalized, degenerate ones dropped and the
// same region listed twice merged (its other names become keywords).
std::vector<DetectedObject> parse_located_objects(std::string_view text, int max_objects);

}  // namespace emai
