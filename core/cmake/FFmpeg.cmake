# -----------------------------------------------------------------------------
# FFmpeg (libavformat, libavcodec, libavutil, libswscale, libswresample), version >= 6.
#
# Default: pkg-config (Linux distro packages, Homebrew, vcpkg with pkgconf).
# Override: -DFFMPEG_ROOT=<dir> containing include/ and lib/ (e.g. a BtbN
#           "shared" build on Windows).
#
# Result: imported target `emai::ffmpeg` and EMAI_FFMPEG_RUNTIME_FILES
#         (DLLs to bundle on Windows when FFMPEG_ROOT is used).
# -----------------------------------------------------------------------------

set(FFMPEG_ROOT "" CACHE PATH "FFmpeg dev package root (include/ + lib/); empty = pkg-config")
set(_emai_ff_libs avformat avcodec avutil swscale swresample)
set(EMAI_FFMPEG_RUNTIME_FILES "")

add_library(emai::ffmpeg INTERFACE IMPORTED GLOBAL)

if(FFMPEG_ROOT)
    target_include_directories(emai::ffmpeg INTERFACE "${FFMPEG_ROOT}/include")
    foreach(_l ${_emai_ff_libs})
        find_library(_emai_ff_${_l} NAMES ${_l} PATHS "${FFMPEG_ROOT}/lib" NO_DEFAULT_PATH NO_CMAKE_FIND_ROOT_PATH REQUIRED)
        target_link_libraries(emai::ffmpeg INTERFACE "${_emai_ff_${_l}}")
    endforeach()
    if(WIN32)
        file(GLOB EMAI_FFMPEG_RUNTIME_FILES "${FFMPEG_ROOT}/bin/*.dll")
    endif()
    # Static builds (scripts/ios/build_ffmpeg.sh) need the system libraries they use.
    if(APPLE AND _emai_ff_avcodec MATCHES "\\.a$")
        target_link_libraries(emai::ffmpeg INTERFACE
            "-framework VideoToolbox" "-framework AudioToolbox" "-framework CoreMedia"
            "-framework CoreVideo" "-framework CoreFoundation" "-framework Security" z bz2 iconv)
    endif()
else()
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(EMAI_FFMPEG REQUIRED IMPORTED_TARGET
        libavformat>=60 libavcodec>=60 libavutil>=58 libswscale>=7 libswresample>=4)
    target_link_libraries(emai::ffmpeg INTERFACE PkgConfig::EMAI_FFMPEG)
endif()
