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

set(_emai_dist "${CMAKE_CURRENT_BINARY_DIR}/emai_dist")
ExternalProject_Add(emai_core
  SOURCE_DIR "${EMAI_CORE_DIR}"
  BINARY_DIR "${CMAKE_CURRENT_BINARY_DIR}/emai_core"
  CMAKE_ARGS
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX=${_emai_dist}
    -DEMAI_BUILD_TESTS=OFF
    -DEMAI_BUILD_CLI=OFF
    ${_emai_extra_args}
  BUILD_COMMAND ${CMAKE_COMMAND} --build <BINARY_DIR> --config Release
  INSTALL_COMMAND ${CMAKE_COMMAND} --install <BINARY_DIR> --config Release --component emai_runtime
  BUILD_ALWAYS ON)

# Relative destination = next to the app executable at install time.
install(DIRECTORY "${_emai_dist}/bin/" DESTINATION . FILES_MATCHING PATTERN "*.dll")

set(emai_engine_bundled_libraries "" PARENT_SCOPE)
