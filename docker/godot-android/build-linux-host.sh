#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_HOST_IMAGE:-playhouse-pc-host}"
OUT_DIR="${REPO_ROOT}/build/linux-host"
ARCHIVE_NAME="${HOST_ARCHIVE_NAME:-playhouse-host-linux-x86_64.tar.gz}"

# Re-exec inside the pc-host Docker image when running on a host without Godot/CMake toolchain.
if ! command -v godot >/dev/null 2>&1 || ! command -v cmake >/dev/null 2>&1 || ! command -v patchelf >/dev/null 2>&1; then
  exec docker run --rm --init \
    -v "${REPO_ROOT}:/workspace" \
    -v "playhouse-stream-build:/tmp/playhouse_stream_build" \
    -e "HOST_ARCHIVE_NAME=${ARCHIVE_NAME}" \
    -e "GODOT_TIMEOUT_SEC=${GODOT_TIMEOUT_SEC:-300}" \
    -e "SKIP_WEB_DIST=${SKIP_WEB_DIST:-0}" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-linux-host.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
GDEXT_DIR="${PROJECT_DIR}/gdext/playhouse_stream"
GDEXT_BUILD_DIR="/tmp/playhouse_stream_build"
GDEXT_BIN_DIR="${GDEXT_DIR}/bin"
STAGE_DIR="/workspace/build/linux-host"
STAGE_LIB_DIR="${STAGE_DIR}/lib"
GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

echo "==> 1/5 Building playhouse_stream C++ GDExtension (Release)..."
mkdir -p "${GDEXT_BUILD_DIR}" "${GDEXT_BIN_DIR}"
cmake -S "${GDEXT_DIR}" -B "${GDEXT_BUILD_DIR}" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DGODOT_CPP_DIR="${GODOT_CPP_DIR:-/opt/deps/godot-cpp}" \
  -DLIBDATACHANNEL_DIR="${LIBDATACHANNEL_DIR:-/opt/deps/libdatachannel}" \
  -DPLAYHOUSE_BUILD_TESTS=ON
cmake --build "${GDEXT_BUILD_DIR}" --parallel

echo "==> Running C++ GDExtension tests..."
ctest --test-dir "${GDEXT_BUILD_DIR}" --output-on-failure

BUILT_SO="$(find "${GDEXT_BUILD_DIR}" "${GDEXT_BIN_DIR}" -maxdepth 3 -name 'libplayhouse_stream*.so' -type f | head -n 1 || true)"
if [[ -z "${BUILT_SO}" ]]; then
  echo "ERROR: Failed to locate built libplayhouse_stream.linux.x86_64.so" >&2
  exit 1
fi
TARGET_SO="${GDEXT_BIN_DIR}/libplayhouse_stream.linux.x86_64.so"
if [[ "$(readlink -f "${BUILT_SO}")" != "$(readlink -f "${TARGET_SO}")" ]]; then
  cp -f "${BUILT_SO}" "${TARGET_SO}"
fi

echo "==> 2/5 Importing Godot project & exporting Linux PC Host..."
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}" "${STAGE_LIB_DIR}"
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --export-release "Linux PC Host" "${STAGE_DIR}/playhouse-host.x86_64"

if [[ ! -s "${STAGE_DIR}/playhouse-host.x86_64" || ! -s "${STAGE_DIR}/playhouse-host.pck" ]]; then
  echo "ERROR: Linux PC Host export missing binary or .pck in ${STAGE_DIR}" >&2
  exit 1
fi
cp -f "${GDEXT_BIN_DIR}/libplayhouse_stream.linux.x86_64.so" "${STAGE_DIR}/libplayhouse_stream.linux.x86_64.so"

echo "==> 3/5 Bundling non-glibc shared libraries with \$ORIGIN/lib RPATH..."
bundle_deps() {
  local target="$1"
  ldd "${target}" 2>/dev/null | awk '/=> \// {print $3}' | while read -r dep; do
    local base
    base="$(basename "${dep}")"
    case "${base}" in
      libc.so*|libm.so*|libpthread.so*|libdl.so*|librt.so*|libgcc_s.so*|libstdc++.so*|ld-linux*|libresolv.so*|libnsl.so*|libutil.so*|libGL*.so*|libEGL*.so*|libvulkan*.so*|libX11*.so*|libXext*.so*|libXfixes*.so*|libxcb*.so*|libdrm*.so*|libasound*.so*|libpulse*.so*|libdbus*.so*|libsystemd*.so*|libwayland*.so*|libexpat*.so*|libzstd*.so*|libglib*.so*|libudev*.so*|libgbm*.so*|libglapi*.so*|libva*.so*|libvdpau*.so*|libnvidia*.so*|libcuda*.so*)
        continue
        ;;
    esac
    if [[ ! -f "${STAGE_LIB_DIR}/${base}" ]]; then
      cp -L "${dep}" "${STAGE_LIB_DIR}/${base}"
    fi
  done
}

bundle_deps "${STAGE_DIR}/libplayhouse_stream.linux.x86_64.so"
if command -v patchelf >/dev/null 2>&1; then
  patchelf --set-rpath '$ORIGIN/lib:$ORIGIN' "${STAGE_DIR}/libplayhouse_stream.linux.x86_64.so"
  patchelf --set-rpath '$ORIGIN/lib:$ORIGIN' "${STAGE_DIR}/playhouse-host.x86_64" || true
  for bundled_so in "${STAGE_LIB_DIR}"/*.so*; do
    if [[ -f "${bundled_so}" ]]; then
      patchelf --set-rpath '$ORIGIN' "${bundled_so}" || true
    fi
  done
fi

echo "==> 4/5 Bundling React dist/ & launcher wrapper..."
if [[ "${SKIP_WEB_DIST:-0}" != "1" && -d /workspace/dist ]]; then
  cp -r /workspace/dist "${STAGE_DIR}/dist"
elif [[ "${SKIP_WEB_DIST:-0}" != "1" ]]; then
  echo "WARN: /workspace/dist not found; run 'npm run build' on the host before packaging to embed Web Receiver/Studio assets." >&2
fi

cat > "${STAGE_DIR}/run-playhouse-host.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${DIR}/playhouse-host.x86_64" --host-stream --static-dir="${DIR}/dist" "$@"
EOF
chmod +x "${STAGE_DIR}/run-playhouse-host.sh" "${STAGE_DIR}/playhouse-host.x86_64"

echo "==> 5/5 Packaging ${ARCHIVE_NAME}..."
rm -f "/workspace/${ARCHIVE_NAME}"
tar -C "${STAGE_DIR}/.." -czf "/workspace/${ARCHIVE_NAME}" "$(basename "${STAGE_DIR}")"
echo "==> Packaged Linux PC Host successfully: /workspace/${ARCHIVE_NAME} ($(du -h "/workspace/${ARCHIVE_NAME}" | cut -f1))"
