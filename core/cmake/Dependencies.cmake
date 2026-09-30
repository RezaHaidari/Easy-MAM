# -----------------------------------------------------------------------------
# Third-party dependencies of the emai core.
#
# Every external library is pinned and configured here and nowhere else.
# Each pin can be overridden from the command line, e.g.
#   cmake -DEMAI_ORT_VERSION=1.29.1 -DEMAI_LLAMA_TAG=b11000 ...
# or replaced by a local/system build:
#   -DONNXRUNTIME_ROOT=/opt/onnxruntime   (custom ORT build, any execution provider)
#   -DFFMPEG_ROOT=C:/ffmpeg               (FFmpeg dev package when pkg-config is unavailable)
#   -DFETCHCONTENT_SOURCE_DIR_LLAMA_CPP=/src/llama.cpp   (local llama.cpp checkout)
#   -DFETCHCONTENT_SOURCE_DIR_WHISPER_CPP=/src/whisper.cpp
#   -DEMAI_USE_SYSTEM_DEPS=ON             (find_package for json/sentencepiece/doctest)
# -----------------------------------------------------------------------------

include(FetchContent)
# Show git/download progress: the first configure fetches a few hundred MB.
set(FETCHCONTENT_QUIET OFF)
# sentencepiece is added with EXCLUDE_FROM_ALL through FetchContent_Populate.
if(POLICY CMP0169)
    cmake_policy(SET CMP0169 OLD)
endif()

# ---- versions ---------------------------------------------------------------
set(EMAI_ORT_VERSION        "1.30.0"   CACHE STRING "ONNX Runtime prebuilt version")
set(EMAI_ORT_FLAVOR         "cpu"      CACHE STRING "ONNX Runtime package flavor: cpu | cuda | directml")
set_property(CACHE EMAI_ORT_FLAVOR PROPERTY STRINGS cpu cuda directml)
set(EMAI_LLAMA_TAG          "b11168"   CACHE STRING "llama.cpp git tag")
set(EMAI_JSON_VERSION       "3.12.0"   CACHE STRING "nlohmann/json version")
set(EMAI_SENTENCEPIECE_TAG  "v0.2.2"   CACHE STRING "google/sentencepiece git tag")
set(EMAI_STB_COMMIT         "2c980bb59875b0d32144a71867fbdebb2f77cd20" CACHE STRING "nothings/stb commit")
set(EMAI_DOCTEST_TAG        "v2.5.3"   CACHE STRING "doctest git tag")
set(EMAI_WHISPER_TAG        "v1.9.4"   CACHE STRING "whisper.cpp git tag")

# Third-party libraries are linked statically into libemai (emai itself is an
# explicit SHARED target). Forced because llama.cpp/whisper.cpp declare their own
# BUILD_SHARED_LIBS option, which would otherwise leak into sentencepiece/abseil.
set(BUILD_SHARED_LIBS OFF CACHE BOOL "Build third-party dependencies as shared libraries" FORCE)

option(EMAI_USE_SYSTEM_DEPS "Use find_package() for header/utility libraries instead of FetchContent" OFF)

# ---- nlohmann/json ----------------------------------------------------------
if(EMAI_USE_SYSTEM_DEPS)
    find_package(nlohmann_json 3.11 REQUIRED)
else()
    FetchContent_Declare(nlohmann_json
        URL https://github.com/nlohmann/json/releases/download/v${EMAI_JSON_VERSION}/json.tar.xz
        DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
    set(JSON_Install OFF CACHE INTERNAL "")
    FetchContent_MakeAvailable(nlohmann_json)
endif()

# ---- stb (stb_image_write for thumbnails) -----------------------------------
message(STATUS "emai: fetching stb")
FetchContent_Declare(stb
    GIT_REPOSITORY https://github.com/nothings/stb.git
    GIT_TAG ${EMAI_STB_COMMIT})
FetchContent_MakeAvailable(stb)  # header-only, no CMakeLists: just populates
add_library(emai_stb INTERFACE)
target_include_directories(emai_stb SYSTEM INTERFACE ${stb_SOURCE_DIR})

# ---- sentencepiece (SigLIP2 / Gemma tokenizer) ------------------------------
if(EMAI_WITH_SENTENCEPIECE)
    if(EMAI_USE_SYSTEM_DEPS)
        find_package(PkgConfig REQUIRED)
        pkg_check_modules(SENTENCEPIECE REQUIRED IMPORTED_TARGET sentencepiece)
        add_library(emai_sentencepiece ALIAS PkgConfig::SENTENCEPIECE)
    else()
        message(STATUS "emai: fetching sentencepiece ${EMAI_SENTENCEPIECE_TAG}")
        FetchContent_Declare(sentencepiece
            GIT_REPOSITORY https://github.com/google/sentencepiece.git
            GIT_TAG ${EMAI_SENTENCEPIECE_TAG}
            GIT_SHALLOW TRUE)
        set(SPM_ENABLE_SHARED OFF CACHE BOOL "" FORCE)
        set(SPM_ENABLE_TCMALLOC OFF CACHE BOOL "" FORCE)
        set(SPM_BUILD_TEST OFF CACHE BOOL "" FORCE)
        set(SPM_ENABLE_NFKC_COMPILE OFF CACHE BOOL "" FORCE)
        # sentencepiece's CMake calls set_xcode_property() (from the ios-cmake toolchain)
        # for its command-line tools on iOS; we build neither with Xcode nor those tools.
        if(CMAKE_SYSTEM_NAME STREQUAL "iOS" AND NOT COMMAND set_xcode_property)
            function(set_xcode_property)
            endfunction()
        endif()
        FetchContent_GetProperties(sentencepiece)
        if(NOT sentencepiece_POPULATED)
            FetchContent_Populate(sentencepiece)
            # Build only the static library, not the command-line trainers/encoders.
            add_subdirectory(${sentencepiece_SOURCE_DIR} ${sentencepiece_BINARY_DIR} EXCLUDE_FROM_ALL)
        endif()
        set_target_properties(sentencepiece-static PROPERTIES POSITION_INDEPENDENT_CODE ON)
        add_library(emai_sentencepiece INTERFACE)
        target_link_libraries(emai_sentencepiece INTERFACE sentencepiece-static)
        target_include_directories(emai_sentencepiece SYSTEM INTERFACE ${sentencepiece_SOURCE_DIR}/src ${sentencepiece_SOURCE_DIR})
    endif()
endif()

# ---- ONNX Runtime -----------------------------------------------------------
include(${CMAKE_CURRENT_LIST_DIR}/OnnxRuntime.cmake)

# ---- FFmpeg -----------------------------------------------------------------
include(${CMAKE_CURRENT_LIST_DIR}/FFmpeg.cmake)

# ---- llama.cpp (libllama + libmtmd, statically linked into emai) ------------
if(EMAI_WITH_LLAMA)
    message(STATUS "emai: fetching llama.cpp ${EMAI_LLAMA_TAG} (large, first run only)")
    FetchContent_Declare(llama_cpp
        GIT_REPOSITORY https://github.com/ggml-org/llama.cpp.git
        GIT_TAG ${EMAI_LLAMA_TAG}
        GIT_SHALLOW TRUE)
    # Library-only build: no tools, examples, server, tests or common helpers.
    set(LLAMA_BUILD_COMMON   OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_TESTS    OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_TOOLS    OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_SERVER   OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_APP      OFF CACHE BOOL "" FORCE)
    set(LLAMA_BUILD_MTMD     ON  CACHE BOOL "" FORCE)
    set(LLAMA_SUBPROCESS     OFF CACHE BOOL "" FORCE)
    set(LLAMA_OPENSSL        OFF CACHE BOOL "" FORCE)
    set(LLAMA_ALL_WARNINGS   OFF CACHE BOOL "" FORCE)
    # Portable binaries by default; pass -DGGML_NATIVE=ON for a build tuned to this CPU.
    if(NOT DEFINED GGML_NATIVE)
        set(GGML_NATIVE OFF CACHE BOOL "ggml: optimize for the build machine's CPU")
    endif()
    # GPU backends are selected with the usual ggml switches, which pass straight through:
    #   -DGGML_CUDA=ON | -DGGML_METAL=ON (default on Apple) | -DGGML_VULKAN=ON
    if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
        # As llama.cpp's own build-xcframework.sh: Metal shaders compiled into the
        # library (no .metallib next to it), Accelerate BLAS, no OpenMP. iOS 26 runs on
        # A13 and later, which all have the dot-product and fp16 instructions.
        set(GGML_METAL ON CACHE BOOL "" FORCE)
        set(GGML_METAL_EMBED_LIBRARY ON CACHE BOOL "" FORCE)
        set(GGML_BLAS ON CACHE BOOL "" FORCE)
        set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
        set(GGML_CPU_ARM_ARCH "armv8.2-a+dotprod+fp16" CACHE STRING "" FORCE)
    endif()
    FetchContent_MakeAvailable(llama_cpp)
    foreach(_t llama mtmd ggml ggml-base ggml-cpu)
        if(TARGET ${_t})
            set_target_properties(${_t} PROPERTIES POSITION_INDEPENDENT_CODE ON)
        endif()
    endforeach()
endif()

# ---- whisper.cpp (speech transcript, statically linked into emai) -------------
# Declared after llama.cpp so both share one ggml build (whisper's CMake skips
# its bundled ggml when the target already exists).
if(EMAI_WITH_WHISPER)
    message(STATUS "emai: fetching whisper.cpp ${EMAI_WHISPER_TAG}")
    FetchContent_Declare(whisper_cpp
        GIT_REPOSITORY https://github.com/ggml-org/whisper.cpp.git
        GIT_TAG ${EMAI_WHISPER_TAG}
        GIT_SHALLOW TRUE)
    set(WHISPER_BUILD_TESTS    OFF CACHE BOOL "" FORCE)
    set(WHISPER_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
    set(WHISPER_BUILD_SERVER   OFF CACHE BOOL "" FORCE)
    set(WHISPER_ALL_WARNINGS   OFF CACHE BOOL "" FORCE)
    set(WHISPER_CURL           OFF CACHE BOOL "" FORCE)
    set(WHISPER_SDL2           OFF CACHE BOOL "" FORCE)
    if(NOT DEFINED GGML_NATIVE)
        set(GGML_NATIVE OFF CACHE BOOL "ggml: optimize for the build machine's CPU")
    endif()
    FetchContent_MakeAvailable(whisper_cpp)
    foreach(_t whisper ggml ggml-base ggml-cpu)
        if(TARGET ${_t})
            set_target_properties(${_t} PROPERTIES POSITION_INDEPENDENT_CODE ON)
        endif()
    endforeach()
endif()

# ---- doctest (tests only) ---------------------------------------------------
if(EMAI_BUILD_TESTS)
    if(EMAI_USE_SYSTEM_DEPS)
        find_package(doctest REQUIRED)
    else()
        FetchContent_Declare(doctest
            GIT_REPOSITORY https://github.com/doctest/doctest.git
            GIT_TAG ${EMAI_DOCTEST_TAG}
            GIT_SHALLOW TRUE)
        set(DOCTEST_NO_INSTALL ON CACHE BOOL "" FORCE)
        FetchContent_MakeAvailable(doctest)
    endif()
endif()
