# Unit tests (pure logic) and an end-to-end integration test that runs the real
# FFmpeg + ONNX Runtime pipeline on synthetic fixtures (tools/testdata).

add_executable(emai_tests
    test_main.cpp
    test_common.cpp
    test_config.cpp
    test_temporal.cpp
    test_scoring.cpp
    test_tokenizer.cpp
    test_verify_prompt.cpp
    test_registry.cpp
    test_metrics.cpp
    test_c_api.cpp
    test_integration.cpp
    test_analysis.cpp
    test_analyze_integration.cpp
    test_memory.cpp
    test_proxy.cpp
    test_image.cpp
    test_search_index.cpp
    test_generate.cpp
)
target_link_libraries(emai_tests PRIVATE emai_core doctest::doctest)
target_compile_definitions(emai_tests PRIVATE
    EMAI_REPO_DIR="${PROJECT_SOURCE_DIR}/.."
    EMAI_FIXTURES_DIR="${CMAKE_BINARY_DIR}/fixtures"
    EMAI_WHISPER_SAMPLES="${whisper_cpp_SOURCE_DIR}/samples")
if(UNIX AND NOT APPLE)
    set_target_properties(emai_tests PROPERTIES BUILD_RPATH "${ONNXRUNTIME_ROOT}/lib")
elseif(CMAKE_SYSTEM_NAME STREQUAL "iOS")
    set_target_properties(emai_tests PROPERTIES BUILD_RPATH "${CMAKE_BINARY_DIR}")  # emai.framework
elseif(APPLE)
    set_target_properties(emai_tests PROPERTIES BUILD_RPATH "${ONNXRUNTIME_ROOT}/lib")
endif()
if(WIN32)
    add_custom_command(TARGET emai_tests POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different ${EMAI_ORT_RUNTIME_FILES} ${EMAI_FFMPEG_RUNTIME_FILES}
                $<TARGET_FILE_DIR:emai_tests>
        COMMAND_EXPAND_LISTS)
endif()

# C API test links the shared library the way the Flutter app does.
target_link_libraries(emai_tests PRIVATE emai)

find_package(Python3 COMPONENTS Interpreter)
if(Python3_FOUND)
    add_test(NAME make_fixtures
             COMMAND Python3::Interpreter ${PROJECT_SOURCE_DIR}/../tools/testdata/make_fixtures.py
                     --out ${CMAKE_BINARY_DIR}/fixtures)
    set_tests_properties(make_fixtures PROPERTIES FIXTURES_SETUP fixtures)
endif()

add_test(NAME unit COMMAND emai_tests --test-suite-exclude=integration,models)
add_test(NAME integration COMMAND emai_tests --test-suite=integration)
# Real models (EMAI_TEST_LLM / EMAI_TEST_WHISPER); each case skips itself when they are not set.
add_test(NAME models COMMAND emai_tests --test-suite=models)
if(Python3_FOUND)
    set_tests_properties(integration PROPERTIES FIXTURES_REQUIRED fixtures)
endif()
