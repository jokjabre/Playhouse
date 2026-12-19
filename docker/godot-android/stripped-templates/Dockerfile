FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG GODOT_VERSION=4.4.1
ARG EMSDK_VERSION=3.1.64
ARG ANDROID_CMDLINE_TOOLS_VERSION=13114758
ARG ANDROID_NDK_VERSION=23.2.8568313

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    cmake \
    curl \
    git \
    ninja-build \
    openjdk-17-jdk-headless \
    pkg-config \
    python3 \
    python3-pip \
    scons \
    unzip \
    xz-utils \
    zip \
  && rm -rf /var/lib/apt/lists/*

ENV HOME=/root \
    JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    ANDROID_NDK_ROOT=/opt/android-sdk/ndk/${ANDROID_NDK_VERSION} \
    EMSDK=/opt/emsdk \
    PATH=/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:/usr/local/bin:${PATH}

# Emscripten SDK
RUN git clone --depth 1 https://github.com/emscripten-core/emsdk.git /opt/emsdk && \
    cd /opt/emsdk && \
    ./emsdk install "${EMSDK_VERSION}" && \
    ./emsdk activate "${EMSDK_VERSION}" && \
    rm -rf /opt/emsdk/.git

# Android SDK + NDK r23c
RUN mkdir -p "${ANDROID_HOME}/cmdline-tools" /tmp/android-tools && \
    curl -fsSL "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VERSION}_latest.zip" -o /tmp/cmdline-tools.zip && \
    unzip -q /tmp/cmdline-tools.zip -d /tmp/android-tools && \
    mv /tmp/android-tools/cmdline-tools "${ANDROID_HOME}/cmdline-tools/latest" && \
    rm -rf /tmp/cmdline-tools.zip /tmp/android-tools && \
    seq 1 100 | sed 's/.*/y/' | sdkmanager --sdk_root="${ANDROID_HOME}" --licenses >/dev/null && \
    sdkmanager --sdk_root="${ANDROID_HOME}" \
      "platform-tools" \
      "platforms;android-34" \
      "build-tools;34.0.0" \
      "ndk;${ANDROID_NDK_VERSION}" \
      "cmake;3.22.1"

# Godot 4.4.1-stable source
RUN mkdir -p /src && \
    curl -fsSL "https://github.com/godotengine/godot/archive/refs/tags/${GODOT_VERSION}-stable.tar.gz" -o /tmp/godot-src.tar.gz && \
    tar -xzf /tmp/godot-src.tar.gz -C /src && \
    mv "/src/godot-${GODOT_VERSION}-stable" /src/godot && \
    rm -f /tmp/godot-src.tar.gz

# Official Godot Swappy Frame Pacing prebuilt static libraries for stutter-free Android TV 60 FPS
RUN mkdir -p /tmp/swappy && \
    curl -fsSL "https://github.com/godotengine/godot-swappy/releases/download/from-source-2025-01-31/godot-swappy.zip" -o /tmp/swappy.zip && \
    unzip -q /tmp/swappy.zip -d /tmp/swappy && \
    for abi in arm64-v8a armeabi-v7a x86 x86_64; do \
      found="$(find /tmp/swappy -path "*/${abi}/libswappy_static.a" -print -quit)"; \
      test -n "${found}" && mkdir -p "/src/godot/thirdparty/swappy-frame-pacing/${abi}" && cp -f "${found}" "/src/godot/thirdparty/swappy-frame-pacing/${abi}/libswappy_static.a"; \
    done && \
    rm -rf /tmp/swappy /tmp/swappy.zip && \
    for abi in arm64-v8a armeabi-v7a x86 x86_64; do \
      test -s "/src/godot/thirdparty/swappy-frame-pacing/${abi}/libswappy_static.a"; \
    done

COPY custom.py playhouse.build compile-templates.sh /opt/playhouse-builder/
RUN chmod +x /opt/playhouse-builder/compile-templates.sh

WORKDIR /src/godot
ENTRYPOINT ["/opt/playhouse-builder/compile-templates.sh"]
