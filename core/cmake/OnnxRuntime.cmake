# -----------------------------------------------------------------------------
# ONNX Runtime
#
# Default: download the official prebuilt package for this platform.
#   EMAI_ORT_VERSION  - release version (see Dependencies.cmake)
#   EMAI_ORT_FLAVOR   - cpu | cuda (Linux/Windows, CUDA 12) | directml (Windows, from NuGet)
# Override: -DONNXRUNTIME_ROOT=<dir> with include/ and lib/ from any custom build
#           (e.g. with TensorRT, OpenVINO or QNN execution providers).
#
# Result: imported target `emai::onnxruntime` and the list EMAI_ORT_RUNTIME_FILES
#         (shared libraries that must ship next to libemai).
# -----------------------------------------------------------------------------

set(ONNXRUNTIME_ROOT "" CACHE PATH "Use an existing ONNX Runtime (include/ + lib/) instead of downloading")

# iOS: the static xcframework Microsoft publishes for CocoaPods (CoreML EP included),
# linked into libemai, so nothing ships next to it.
if(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set(_v ${EMAI_ORT_VERSION})
    set(_dest "${CMAKE_BINARY_DIR}/_deps/onnxruntime-ios-${_v}")
    if(NOT EXISTS "${_dest}/.complete")
        set(_url "https://download.onnxruntime.ai/pod-archive-onnxruntime-c-${_v}.zip")
        message(STATUS "Downloading ONNX Runtime ${_v} for iOS: ${_url}")
        file(DOWNLOAD "${_url}" "${_dest}.zip" SHOW_PROGRESS STATUS _st TLS_VERIFY ON)
        list(GET _st 0 _code)
        if(NOT _code EQUAL 0)
            message(FATAL_ERROR "ONNX Runtime download failed: ${_st}")
        endif()
        file(REMOVE_RECURSE "${_dest}")
        file(ARCHIVE_EXTRACT INPUT "${_dest}.zip" DESTINATION "${_dest}")
        file(REMOVE "${_dest}.zip")
        file(TOUCH "${_dest}/.complete")
    endif()
    if(CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
        set(_slice "ios-arm64_x86_64-simulator")
    else()
        set(_slice "ios-arm64")
    endif()
    add_library(emai::onnxruntime STATIC IMPORTED GLOBAL)
    set_target_properties(emai::onnxruntime PROPERTIES
        IMPORTED_LOCATION "${_dest}/onnxruntime.xcframework/${_slice}/onnxruntime.framework/onnxruntime"
        INTERFACE_INCLUDE_DIRECTORIES "${_dest}/Headers"
        INTERFACE_LINK_LIBRARIES "-framework CoreML;-framework Foundation;-framework UIKit;-framework Network")
    set(EMAI_ORT_RUNTIME_FILES "")
    message(STATUS "ONNX Runtime: ${_dest} (${_slice})")
    return()
endif()

if(NOT ONNXRUNTIME_ROOT)
    set(_v ${EMAI_ORT_VERSION})
    set(_gh "https://github.com/microsoft/onnxruntime/releases/download/v${_v}")
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
        if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64")
            set(_pkg "onnxruntime-linux-aarch64-${_v}")
        elseif(EMAI_ORT_FLAVOR STREQUAL "cuda")
            set(_pkg "onnxruntime-linux-x64-gpu-${_v}")
        else()
            set(_pkg "onnxruntime-linux-x64-${_v}")
        endif()
        set(_url "${_gh}/${_pkg}.tgz")
    elseif(APPLE)
        # Recent releases ship Apple Silicon only (no universal2 / x86_64 packages).
        if(NOT CMAKE_SYSTEM_PROCESSOR MATCHES "arm64|aarch64" AND NOT CMAKE_OSX_ARCHITECTURES MATCHES "arm64")
            message(FATAL_ERROR "No prebuilt ONNX Runtime ${_v} for Intel Macs. Use an older release "
                                "(-DEMAI_ORT_VERSION=...) or a local build (-DONNXRUNTIME_ROOT=...).")
        endif()
        set(_pkg "onnxruntime-osx-arm64-${_v}")
        set(_url "${_gh}/${_pkg}.tgz")
    elseif(WIN32)
        if(EMAI_ORT_FLAVOR STREQUAL "directml")
            set(_pkg "Microsoft.ML.OnnxRuntime.DirectML.${_v}")
            set(_url "https://www.nuget.org/api/v2/package/Microsoft.ML.OnnxRuntime.DirectML/${_v}")
        elseif(EMAI_ORT_FLAVOR STREQUAL "cuda")
            set(_pkg "onnxruntime-win-x64-gpu-${_v}")
            set(_url "${_gh}/${_pkg}.zip")
        else()
            set(_pkg "onnxruntime-win-x64-${_v}")
            set(_url "${_gh}/${_pkg}.zip")
        endif()
    else()
        message(FATAL_ERROR "No prebuilt ONNX Runtime for ${CMAKE_SYSTEM_NAME}; set ONNXRUNTIME_ROOT.")
    endif()

    set(_dest "${CMAKE_BINARY_DIR}/_deps/onnxruntime-${EMAI_ORT_FLAVOR}-${_v}")
    if(NOT EXISTS "${_dest}/.complete")
        message(STATUS "Downloading ONNX Runtime ${_v} (${EMAI_ORT_FLAVOR}): ${_url}")
        set(_archive "${CMAKE_BINARY_DIR}/_deps/${_pkg}.archive")
        file(DOWNLOAD "${_url}" "${_archive}" SHOW_PROGRESS STATUS _st TLS_VERIFY ON)
        list(GET _st 0 _code)
        if(NOT _code EQUAL 0)
            message(FATAL_ERROR "ONNX Runtime download failed: ${_st}")
        endif()
        file(REMOVE_RECURSE "${_dest}")
        file(ARCHIVE_EXTRACT INPUT "${_archive}" DESTINATION "${_dest}/raw")
        file(REMOVE "${_archive}")
        # Normalize the layout to <dest>/include and <dest>/lib.
        if(EMAI_ORT_FLAVOR STREQUAL "directml" AND WIN32)
            file(COPY "${_dest}/raw/build/native/include/" DESTINATION "${_dest}/include")
            file(COPY "${_dest}/raw/runtimes/win-x64/native/" DESTINATION "${_dest}/lib")
        else()
            file(COPY "${_dest}/raw/${_pkg}/include/" DESTINATION "${_dest}/include")
            file(COPY "${_dest}/raw/${_pkg}/lib/" DESTINATION "${_dest}/lib")
        endif()
        file(REMOVE_RECURSE "${_dest}/raw")
        file(TOUCH "${_dest}/.complete")
    endif()
    set(ONNXRUNTIME_ROOT "${_dest}" CACHE PATH "" FORCE)
endif()

find_path(EMAI_ORT_INCLUDE_DIR onnxruntime_cxx_api.h
    PATHS "${ONNXRUNTIME_ROOT}/include" "${ONNXRUNTIME_ROOT}/include/onnxruntime"
    "${ONNXRUNTIME_ROOT}/include/onnxruntime/core/session"
    NO_DEFAULT_PATH REQUIRED)
find_library(EMAI_ORT_LIBRARY NAMES onnxruntime
    PATHS "${ONNXRUNTIME_ROOT}/lib" NO_DEFAULT_PATH REQUIRED)

add_library(emai::onnxruntime SHARED IMPORTED GLOBAL)
if(WIN32)
    set_target_properties(emai::onnxruntime PROPERTIES
        IMPORTED_IMPLIB "${EMAI_ORT_LIBRARY}"
        IMPORTED_LOCATION "${ONNXRUNTIME_ROOT}/lib/onnxruntime.dll")
else()
    set_target_properties(emai::onnxruntime PROPERTIES IMPORTED_LOCATION "${EMAI_ORT_LIBRARY}")
endif()
target_include_directories(emai::onnxruntime INTERFACE "${EMAI_ORT_INCLUDE_DIR}")

# Every shared library of the ORT package (provider libs included) must be bundled.
if(WIN32)
    file(GLOB EMAI_ORT_RUNTIME_FILES "${ONNXRUNTIME_ROOT}/lib/*.dll")
elseif(APPLE)
    # Ship the install name libemai links against (@rpath/libonnxruntime.1.dylib).
    file(GLOB EMAI_ORT_RUNTIME_FILES "${ONNXRUNTIME_ROOT}/lib/libonnxruntime.[0-9].dylib")
    if(NOT EMAI_ORT_RUNTIME_FILES)
        file(GLOB EMAI_ORT_RUNTIME_FILES "${ONNXRUNTIME_ROOT}/lib/*.dylib")
    endif()
else()
    # Ship the SONAME file (libonnxruntime.so.1) plus provider plugins, not every symlink.
    file(GLOB EMAI_ORT_RUNTIME_FILES "${ONNXRUNTIME_ROOT}/lib/libonnxruntime.so.[0-9]"
                                     "${ONNXRUNTIME_ROOT}/lib/libonnxruntime_providers_*.so")
    if(NOT EMAI_ORT_RUNTIME_FILES)
        file(GLOB EMAI_ORT_RUNTIME_FILES "${ONNXRUNTIME_ROOT}/lib/libonnxruntime.so*")
    endif()
endif()
message(STATUS "ONNX Runtime: ${ONNXRUNTIME_ROOT}")
