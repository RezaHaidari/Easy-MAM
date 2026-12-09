# Builds the emai core (core/CMakeLists.txt) as an isolated external project
# and ships its runtime component (emai.dll, ONNX Runtime and FFmpeg DLLs)
# next to the executable.
#
# FFmpeg: pass its location through the environment, e.g.
#   set EMAI_CORE_CMAKE_ARGS=-DFFMPEG_ROOT=C:/ffmpeg -DEMAI_ORT_FLAVOR=directml
cmake_minimum_required(VERSION 3.14)
project(emai_engine LANGUAGES C CXX)
include(ExternalProject)

get_filename_component(_emai_plugin_dir "${CMAKE_CURRENT_SOURCE_DIR}" REALPATH)
if(NOT EMAI_CORE_DIR)
  set(EMAI_CORE_DIR "${_emai_plugin_dir}/../../../core")
endif()
separate_arguments(_emai_extra_args NATIVE_COMMAND "$ENV{EMAI_CORE_CMAKE_ARGS}")

# The core's dependencies (abseil inside SentencePiece) nest deep enough to pass MSBuild's
# 260-character path limit inside the Flutter build folder, so a shorter build folder can be
# given through the environment (scripts/build_windows.ps1 does).
if(DEFINED ENV{EMAI_CORE_BINARY_DIR})
  file(TO_CMAKE_PATH "$ENV{EMAI_CORE_BINARY_DIR}" _emai_core_bin)
else()
  set(_emai_core_bin "${CMAKE_CURRENT_BINARY_DIR}/emai_core")
endif()

set(_emai_dist "${CMAKE_CURRENT_BINARY_DIR}/emai_dist")
ExternalProject_Add(emai_core
  SOURCE_DIR "${EMAI_CORE_DIR}"
  BINARY_DIR "${_emai_core_bin}"
  # Step stamps live beside the build folder, so moving it re-runs the configure step.
  STAMP_DIR "${_emai_core_bin}-stamp"
  CMAKE_ARGS
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX=${_emai_dist}
    -DEMAI_BUILD_TESTS=OFF
    -DEMAI_BUILD_CLI=OFF
    ${_emai_extra_args}
  BUILD_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR> --config Release
  INSTALL_COMMAND ${CMAKE_COMMAND} --install <BINARY_DIR> --config Release --component emai_runtime
  BUILD_ALWAYS ON)

# Next to the app executable. Not a relative destination: the app's install prefix is the
# generator expression below, which CMake leaves unevaluated when prepending it to one.
install(DIRECTORY "${_emai_dist}/bin/" DESTINATION "$<TARGET_FILE_DIR:${BINARY_NAME}>"
  COMPONENT Runtime FILES_MATCHING PATTERN "*.dll")

set(emai_engine_bundled_libraries "" PARENT_SCOPE)
