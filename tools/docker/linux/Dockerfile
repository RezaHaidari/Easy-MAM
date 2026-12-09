# Linux build environment for the desktop app: Ubuntu 24.04, the packages from
# scripts/bootstrap.sh and a pinned Flutter. Used by scripts/build_linux.ps1 (Windows)
# and scripts/build_linux_docker.sh (macOS/Linux); the sources are mounted at run time.
FROM ubuntu:24.04

ARG FLUTTER_VERSION=3.47.5
# Optional Flutter download mirror, passed through from the host's environment when set.
ARG FLUTTER_STORAGE_BASE_URL
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential cmake ninja-build pkg-config clang \
      libavformat-dev libavcodec-dev libavutil-dev libswscale-dev libswresample-dev \
      libgtk-3-dev libmpv-dev liblzma-dev libstdc++-14-dev \
      git curl ca-certificates unzip xz-utils zip file rsync python3 \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git /opt/flutter \
    && git config --global --add safe.directory '*'
ENV PATH=/opt/flutter/bin:$PATH \
    PUB_CACHE=/root/.pub-cache \
    FLUTTER_SUPPRESS_ANALYTICS=true
RUN flutter --disable-analytics \
    && flutter config --enable-linux-desktop --no-enable-android --no-enable-web \
    && flutter precache --linux \
    && flutter --version

COPY build-in-container.sh /usr/local/bin/build-in-container
# The checkout may come from Windows with CRLF line endings.
RUN sed -i 's/\r$//' /usr/local/bin/build-in-container && chmod +x /usr/local/bin/build-in-container

ENTRYPOINT ["build-in-container"]
CMD ["release"]
