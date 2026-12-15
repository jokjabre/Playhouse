FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG GODOT_VERSION=4.4.1
ARG GRADLE_VERSION=8.7
ARG ANDROID_CMDLINE_TOOLS_VERSION=13114758

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    git \
    libfontconfig1 \
    libgl1 \
    libvulkan1 \
    libxcursor1 \
    libxi6 \
    libxinerama1 \
    libxrandr2 \
    mesa-vulkan-drivers \
    openjdk-17-jdk-headless \
    python3 \
    unzip \
    xvfb \
  && rm -rf /var/lib/apt/lists/* \
  && if [[ -f /usr/share/vulkan/icd.d/lvp_icd.json && ! -e /usr/share/vulkan/icd.d/lvp_icd.x86_64.json ]]; then \
       ln -s /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; \
     fi

ENV HOME=/root \
    JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    GODOT_ANDROID_SDK_PATH=/opt/android-sdk \
    GRADLE_HOME=/opt/gradle/gradle-${GRADLE_VERSION} \
    PATH=/opt/gradle/gradle-${GRADLE_VERSION}/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:/usr/local/bin:${PATH}

# Android SDK Command-Line Tools, Platform-Tools, API 34 & Build-Tools 34.0.0
RUN test -d "${JAVA_HOME}" && \
    mkdir -p "${ANDROID_HOME}/cmdline-tools" /tmp/android-tools && \
    curl -fsSL "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VERSION}_latest.zip" -o /tmp/cmdline-tools.zip && \
    unzip -q /tmp/cmdline-tools.zip -d /tmp/android-tools && \
    mv /tmp/android-tools/cmdline-tools "${ANDROID_HOME}/cmdline-tools/latest" && \
    rm -rf /tmp/cmdline-tools.zip /tmp/android-tools && \
    seq 1 100 | sed 's/.*/y/' | sdkmanager --sdk_root="${ANDROID_HOME}" --licenses >/dev/null && \
    sdkmanager --sdk_root="${ANDROID_HOME}" "platform-tools" "platforms;android-34" "build-tools;34.0.0" && \
    test -x "${ANDROID_HOME}/platform-tools/adb" && \
    test -x "${ANDROID_HOME}/build-tools/34.0.0/apksigner"

# Gradle 8.7
RUN mkdir -p /opt/gradle && \
    curl -fsSL "https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip" -o /tmp/gradle.zip && \
    unzip -q /tmp/gradle.zip -d /opt/gradle && \
    rm -f /tmp/gradle.zip && \
    gradle --version

# Godot 4.4.1-stable Linux x86_64 binary
RUN mkdir -p /tmp/godot-bin && \
    curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" -o /tmp/godot.zip && \
    unzip -q /tmp/godot.zip -d /tmp/godot-bin && \
    mv "/tmp/godot-bin/Godot_v${GODOT_VERSION}-stable_linux.x86_64" /usr/local/bin/godot && \
    chmod +x /usr/local/bin/godot && \
    rm -rf /tmp/godot.zip /tmp/godot-bin && \
    godot --version

# Godot 4.4.1.stable Android + Web (no-threads) export templates
RUN mkdir -p /tmp/godot-templates "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable" && \
    curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" -o /tmp/templates.tpz && \
    unzip -q /tmp/templates.tpz "templates/android_*" "templates/web_nothreads_*" "templates/version.txt" -d /tmp/godot-templates && \
    mv /tmp/godot-templates/templates/* "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/" && \
    rm -rf /tmp/templates.tpz /tmp/godot-templates && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/android_debug.apk" && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/android_release.apk" && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/android_source.zip" && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/web_nothreads_debug.zip" && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/web_nothreads_release.zip" && \
    test -f "/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/version.txt"

WORKDIR /workspace
