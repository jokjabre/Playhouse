ARG BASE_IMAGE=playhouse-godot-android
FROM ${BASE_IMAGE}

ARG DEBIAN_FRONTEND=noninteractive
ARG GODOT_VERSION=4.4.1
ARG GODOT_CPP_REF=4.4
ARG LIBDATACHANNEL_REF=v0.22.5

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

# C++ GDExtension build toolchain & media/TLS dev libraries
RUN apt-get update && apt-get install -y --no-install-recommends \
    cmake \
    g++ \
    libavcodec-dev \
    libavformat-dev \
    libavutil-dev \
    libopus-dev \
    libssl-dev \
    libswresample-dev \
    libswscale-dev \
    ninja-build \
    patchelf \
    pkg-config \
  && rm -rf /var/lib/apt/lists/*

# Godot 4.4.1.stable Linux x86_64 desktop export templates
RUN mkdir -p /tmp/godot-linux-tpl "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable" && \
    curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" -o /tmp/templates.tpz && \
    unzip -q /tmp/templates.tpz "templates/linux_debug.x86_64" "templates/linux_release.x86_64" "templates/version.txt" -d /tmp/godot-linux-tpl && \
    mv /tmp/godot-linux-tpl/templates/linux_debug.x86_64 "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/" && \
    mv /tmp/godot-linux-tpl/templates/linux_release.x86_64 "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/" && \
    if [[ ! -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/version.txt" ]]; then \
      mv /tmp/godot-linux-tpl/templates/version.txt "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/"; \
    fi && \
    chmod +x \
      "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/linux_debug.x86_64" \
      "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/linux_release.x86_64" && \
    rm -rf /tmp/templates.tpz /tmp/godot-linux-tpl

# Cache pinned godot-cpp (4.4) and libdatachannel sources for offline/deterministic GDExtension builds
RUN mkdir -p /opt/deps && \
    git clone --depth 1 --branch "${GODOT_CPP_REF}" https://github.com/godotengine/godot-cpp.git /opt/deps/godot-cpp && \
    git clone --depth 1 --branch "${LIBDATACHANNEL_REF}" --recurse-submodules --shallow-submodules \
      https://github.com/paullouisageneau/libdatachannel.git /opt/deps/libdatachannel

ENV GODOT_CPP_DIR=/opt/deps/godot-cpp \
    LIBDATACHANNEL_DIR=/opt/deps/libdatachannel

# Build-time toolchain verification
RUN godot --version && \
    cmake --version | head -n 1 && \
    ninja --version && \
    g++ --version | head -n 1 && \
    pkg-config --modversion libavcodec libavformat libswresample libswscale libavutil opus openssl && \
    test -x "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/linux_release.x86_64" && \
    test -x "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/linux_debug.x86_64" && \
    test -f "${GODOT_CPP_DIR}/CMakeLists.txt" && \
    test -f "${LIBDATACHANNEL_DIR}/CMakeLists.txt"

WORKDIR /workspace
