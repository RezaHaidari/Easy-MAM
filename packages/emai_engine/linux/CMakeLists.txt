# Builds the emai core (core/CMakeLists.txt) as an isolated external project
# and ships its runtime component (libemai + ONNX Runtime) inside the app bundle.
#
# Extra core options can be passed through the environment, e.g.
#   EMAI_CORE_CMAKE_ARGS="-DEMAI_ORT_FLAVOR=cuda -DGGML_CUDA=ON" flutter build linux
cmake_minimum_required(VERSION 3.10)
project(emai_engine LANGUAGES C CXX)
include(ExternalProject)

# Flutter reaches plugins through symlinks (.plugin_symlinks), so resolve the
# real location before walking up to the repository's core/ folder.
get_filename_component(_emai_plugin_dir "${CMAKE_CURRENT_SOURCE_DIR}" REALPATH)
if(NOT EMAI_CORE_DIR)  # may be passed with -DEMAI_CORE_DIR=<path>
  set(EMAI_CORE_DIR "${_emai_plugin_dir}/../../../core")
endif()
separate_arguments(_emai_extra_args NATIVE_COMMAND "$ENV{EMAI_CORE_CMAKE_ARGS}")

set(_emai_dist "${CMAKE_CURRENT_BINARY_DIR}/emai_dist")
ExternalProject_Add(emai_core
  SOURCE_DIR "${EMAI_CORE_DIR}"
  BINARY_DIR "${CMAKE_CURRENT_BINARY_DIR}/emai_core"
  CMAKE_ARGS
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
    -DCMAKE_CXX_COMPILER=${CMAKE_CXX_COMPILER}
    -DCMAKE_INSTALL_PREFIX=${_emai_dist}
    -DCMAKE_INSTALL_LIBDIR=lib
    -DEMAI_BUILD_TESTS=OFF
    -DEMAI_BUILD_CLI=OFF
    ${_emai_extra_args}
  INSTALL_COMMAND ${CMAKE_COMMAND} --install <BINARY_DIR> --config Release --component emai_runtime
  BUILD_ALWAYS ON
  USES_TERMINAL_BUILD ON)

# Relative destination = inside the app bundle's lib/ folder at install time.
install(DIRECTORY "${_emai_dist}/lib/" DESTINATION lib FILES_MATCHING PATTERN "*.so*")

set(emai_engine_bundled_libraries "" PARENT_SCOPE)
