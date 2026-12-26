# Linux PC Host Docker Image (`playhouse-pc-host`)

Companion image extending `playhouse-godot-android` so Android-only and Web-only CI workflows remain lean while native Linux PC Host builds have the full C++ GDExtension toolchain and Linux desktop export templates.

## Added Toolchain

- **Godot `4.4.1.stable` Linux desktop templates** (`linux_release.x86_64` & `linux_debug.x86_64`)
- **C++ build tools:** `cmake`, `ninja-build`, `g++`, `pkg-config`, `patchelf`
- **Media & TLS dev libraries:** `libavcodec-dev`, `libswscale-dev`, `libavutil-dev`, `libopus-dev`, `libssl-dev`
- **Cached pinned C++ sources under `/opt/deps/`:**
  - `godot-cpp` (`GODOT_CPP_DIR=/opt/deps/godot-cpp`, ref `4.4`)
  - `libdatachannel` (`LIBDATACHANNEL_DIR=/opt/deps/libdatachannel`, ref `v0.22.5`, submodules initialized)

## Build

Build the base image first (if not already present), then build `playhouse-pc-host`:

```bash
docker build -t playhouse-godot-android docker/godot-android
docker build -t playhouse-pc-host docker/pc-host
```

## Verify

```bash
docker run --rm playhouse-pc-host bash -lc '
  godot --version &&
  cmake --version | head -n 1 &&
  pkg-config --modversion libavcodec libswscale libavutil opus openssl
'
```
