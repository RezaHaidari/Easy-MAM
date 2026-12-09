cmake_minimum_required(VERSION 3.24)

# macOS 14+: matches the prebuilt ONNX Runtime (std::format itself needs 13.3+).
# iOS 26+: background continued processing and the app's minimum (scripts/build_ios.sh).
if(CMAKE_SYSTEM_NAME STREQUAL "iOS" AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "26.0" CACHE STRING "Minimum iOS version")
elseif(APPLE AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "14.0" CACHE STRING "Minimum macOS version")
endif()

project(emai VERSION 0.1.0 DESCRIPTION "Easy MAM AI - offline video temporal tagging engine" LANGUAGES C CXX)

# iOS: the CLI and tests are plain executables, run in the simulator with `simctl spawn`.
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(CMAKE_MACOSX_BUNDLE OFF)
endif()

# ---- options ----------------------------------------------------------------
set(_emai_top OFF)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    set(_emai_top ON)
endif()
option(EMAI_BUILD_TESTS         "Build unit and integration tests"               ${_emai_top})
option(EMAI_BUILD_CLI           "Build the emai_cli command-line tool"           ${_emai_top})
option(EMAI_WITH_LLAMA          "Build the llama.cpp (mtmd) VLM verifier"        ON)
option(EMAI_WITH_SENTENCEPIECE  "Build the SentencePiece tokenizer (SigLIP2)"    ON)
option(EMAI_WITH_WHISPER        "Build the whisper.cpp speech transcriber"       ON)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
# MSVC reports __cplusplus as 199711L unless asked; llama.cpp checks it to cast its
# u8"" literals, which are char8_t in C++20.
if(MSVC)
    add_compile_options($<$<COMPILE_LANGUAGE:CXX>:/Zc:__cplusplus>)
endif()
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

include(cmake/Dependencies.cmake)

# ---- version header ---------------------------------------------------------
configure_file(src/common/build_info.h.in ${CMAKE_CURRENT_BINARY_DIR}/generated/emai/build_info.h @ONLY)

# ---- core library (static, shared by the C API, CLI and tests) ---------------
set(EMAI_CORE_SOURCES
    src/common/error.cpp
    src/common/log.cpp
    src/common/image.cpp
    src/common/fs.cpp
    src/common/strings.cpp
    src/common/memory.cpp
    src/config/json_util.cpp
    src/config/model_spec.cpp
    src/config/pipeline_config.cpp
    src/config/engine_config.cpp
    src/registry/registry.cpp
    src/registry/builtin_backends.cpp
    src/decode/ffmpeg_frame_source.cpp
    src/decode/ffmpeg_common.cpp
    src/decode/proxy.cpp
    src/shots/histogram_shot_detector.cpp
    src/shots/transnetv2_shot_detector.cpp
    src/tokenize/unicode.cpp
    src/tokenize/clip_bpe_tokenizer.cpp
    src/embed/ort_env.cpp
    src/embed/onnx_clip_model.cpp
    src/embed/text_cache.cpp
    src/embed/onnx_external.cpp
    src/segment/mask.cpp
    src/decode/image_decode.cpp
    src/pipeline/image_job.cpp
    src/describe/image_describer.cpp
    src/segment/sam2_segmenter.cpp
    src/scoring/concept_scorer.cpp
    src/temporal/smoothing.cpp
    src/temporal/segments.cpp
    src/verify/verify_prompt.cpp
    src/index/video_index.cpp
    src/index/fingerprint.cpp
    src/pipeline/events.cpp
    src/pipeline/index_job.cpp
    src/pipeline/query_job.cpp
    src/engine/engine.cpp
    src/index/data_cache.cpp
    src/index/search_index.cpp
    src/eval/metrics.cpp
    src/describe/scene_describer.cpp
    src/analysis/annotations.cpp
    src/analysis/vocabulary.cpp
    src/analysis/analysis_windows.cpp
    src/analysis/bm25.cpp
    src/pipeline/analyze_job.cpp
    src/pipeline/search_job.cpp
    src/pipeline/assist_job.cpp
    src/generate/generate_text.cpp
)
if(EMAI_WITH_SENTENCEPIECE)
    list(APPEND EMAI_CORE_SOURCES src/tokenize/sentencepiece_tokenizer.cpp)
endif()
if(EMAI_WITH_LLAMA)
    list(APPEND EMAI_CORE_SOURCES src/verify/llama_mtmd_verifier.cpp)
endif()
if(EMAI_WITH_WHISPER)
    list(APPEND EMAI_CORE_SOURCES src/transcribe/whisper_transcriber.cpp)
endif()

add_library(emai_core STATIC ${EMAI_CORE_SOURCES})
target_include_directories(emai_core
    PUBLIC  ${CMAKE_CURRENT_SOURCE_DIR}/include ${CMAKE_CURRENT_SOURCE_DIR}/src
            ${CMAKE_CURRENT_BINARY_DIR}/generated)
target_link_libraries(emai_core PUBLIC nlohmann_json::nlohmann_json emai::onnxruntime emai::ffmpeg
                                 PRIVATE emai_stb)
target_compile_definitions(emai_core PUBLIC
    EMAI_WITH_LLAMA=$<BOOL:${EMAI_WITH_LLAMA}>
    EMAI_WITH_SENTENCEPIECE=$<BOOL:${EMAI_WITH_SENTENCEPIECE}>
    EMAI_WITH_WHISPER=$<BOOL:${EMAI_WITH_WHISPER}>)
if(EMAI_WITH_SENTENCEPIECE)
    target_link_libraries(emai_core PRIVATE emai_sentencepiece)
endif()
if(EMAI_WITH_LLAMA)
    target_link_libraries(emai_core PRIVATE llama mtmd)
endif()
if(EMAI_WITH_WHISPER)
    target_link_libraries(emai_core PRIVATE whisper)
endif()
find_package(Threads REQUIRED)
target_link_libraries(emai_core PUBLIC Threads::Threads)
if(WIN32)
    target_link_libraries(emai_core PUBLIC psapi)  # process memory statistics
endif()
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    target_compile_definitions(emai_core PUBLIC EMAI_IOS=1)
endif()
if(MSVC)
    target_compile_options(emai_core PRIVATE /W4 /permissive- /utf-8 /wd4251)
else()
    target_compile_options(emai_core PRIVATE -Wall -Wextra -Wpedantic -Wno-unused-parameter)
endif()

# ---- shared library with the stable C ABI ------------------------------------
add_library(emai SHARED src/api/c_api.cpp)
target_link_libraries(emai PRIVATE emai_core)
target_compile_definitions(emai PRIVATE EMAI_BUILDING_LIBRARY)
target_include_directories(emai PUBLIC $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>)
# No SOVERSION: the app loads "libemai.so" by name and checks emai_abi_version() instead.
set_target_properties(emai PROPERTIES
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN ON)
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    # iOS apps embed dynamic libraries as frameworks (emai.framework/emai); everything
    # else (ONNX Runtime, FFmpeg, llama.cpp, whisper.cpp) is linked in statically.
    set_target_properties(emai PROPERTIES
        FRAMEWORK TRUE
        OUTPUT_NAME emai
        MACOSX_FRAMEWORK_IDENTIFIER dev.easymam.emai
        MACOSX_FRAMEWORK_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/cmake/ios/Framework.Info.plist.in"
        MACOSX_FRAMEWORK_BUNDLE_VERSION ${PROJECT_VERSION}
        MACOSX_FRAMEWORK_SHORT_VERSION_STRING ${PROJECT_VERSION}
        INSTALL_NAME_DIR "@rpath"
        BUILD_WITH_INSTALL_NAME_DIR ON)
elseif(APPLE)
    set_target_properties(emai PROPERTIES INSTALL_RPATH "@loader_path" BUILD_WITH_INSTALL_RPATH ON)
elseif(UNIX)
    set_target_properties(emai PROPERTIES INSTALL_RPATH "$ORIGIN" BUILD_WITH_INSTALL_RPATH ON)
endif()

# ---- runtime dependencies ------------------------------------------------------
# Stage the shared libraries libemai needs (ONNX Runtime, FFmpeg DLLs on Windows)
# as regular files under the name the loader looks for, so they can be copied
# next to the app without dangling symlinks.
set(EMAI_RUNTIME_DIR "${CMAKE_BINARY_DIR}/emai_runtime")
set(EMAI_STAGED_RUNTIME_FILES "")
foreach(_f ${EMAI_ORT_RUNTIME_FILES} ${EMAI_FFMPEG_RUNTIME_FILES})
    get_filename_component(_name "${_f}" NAME)
    file(REAL_PATH "${_f}" _real)
    configure_file("${_real}" "${EMAI_RUNTIME_DIR}/${_name}" COPYONLY)
    list(APPEND EMAI_STAGED_RUNTIME_FILES "${EMAI_RUNTIME_DIR}/${_name}")
endforeach()

# Copy runtime deps next to build outputs so tests and the CLI run in-tree.
if(EMAI_STAGED_RUNTIME_FILES)
    add_custom_command(TARGET emai POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different ${EMAI_STAGED_RUNTIME_FILES} $<TARGET_FILE_DIR:emai>
        COMMAND_EXPAND_LISTS)
endif()

# ---- CLI ---------------------------------------------------------------------
if(EMAI_BUILD_CLI)
    add_executable(emai_cli tools/cli/emai_cli.cpp)
    target_link_libraries(emai_cli PRIVATE emai_core)
    if(UNIX AND NOT APPLE)
        set_target_properties(emai_cli PROPERTIES BUILD_RPATH "$ORIGIN;${ONNXRUNTIME_ROOT}/lib")
    elseif(APPLE)
        set_target_properties(emai_cli PROPERTIES BUILD_RPATH "@loader_path;${ONNXRUNTIME_ROOT}/lib")
    endif()
endif()

# ---- tests ---------------------------------------------------------------------
if(EMAI_BUILD_TESTS)
    enable_testing()
    add_subdirectory(tests)
endif()

# ---- install ----------------------------------------------------------------------
# Component "emai_runtime" = everything an application must ship (used by the
# Flutter plugin); "emai_dev" = header and CLI. Third-party install rules
# (llama.cpp, sentencepiece) belong to neither component.
include(GNUInstallDirs)
install(TARGETS emai
    FRAMEWORK DESTINATION ${CMAKE_INSTALL_LIBDIR} COMPONENT emai_runtime
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR} COMPONENT emai_runtime
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT emai_runtime)
if(WIN32)
    install(FILES ${EMAI_STAGED_RUNTIME_FILES} DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT emai_runtime)
else()
    install(FILES ${EMAI_STAGED_RUNTIME_FILES} DESTINATION ${CMAKE_INSTALL_LIBDIR} COMPONENT emai_runtime)
endif()
install(FILES include/emai/emai.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/emai COMPONENT emai_dev)
if(EMAI_BUILD_CLI)
    install(TARGETS emai_cli RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT emai_dev)
endif()
