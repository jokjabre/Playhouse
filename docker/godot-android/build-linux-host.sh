#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_HOST_IMAGE:-playhouse-pc-host}"
OUT_DIR="${REPO_ROOT}/.temp/build/linux-host"
ARCHIVE_NAME="${HOST_ARCHIVE_NAME:-playhouse-host-linux-x86_64.tar.gz}"

# Re-exec inside the pc-host Docker image when running on a host without Godot/CMake toolchain.
if ! command -v godot >/dev/null 2>&1 || ! command -v cmake >/dev/null 2>&1 || ! command -v patchelf >/dev/null 2>&1; then
  docker_env=()
  for var in \
    PLAYHOUSE_FIREBASE_API_KEY \
    PLAYHOUSE_FIREBASE_PROJECT_ID \
    PLAYHOUSE_FIREBASE_AUTH_DOMAIN \
    PLAYHOUSE_FIREBASE_APP_ID \
    VITE_FIREBASE_API_KEY \
    VITE_FIREBASE_PROJECT_ID \
    VITE_FIREBASE_AUTH_DOMAIN \
    VITE_FIREBASE_APP_ID \
    PLAYHOUSE_REMOTE_BASE_URL; do
    if [[ -n "${!var:-}" ]]; then
      docker_env+=(-e "${var}=${!var}")
    fi
  done
  exec docker run --rm --init \
    -v "${REPO_ROOT}:/workspace" \
    -v "playhouse-stream-build:/tmp/playhouse_stream_build" \
    -e "HOST_ARCHIVE_NAME=${ARCHIVE_NAME}" \
    -e "GODOT_TIMEOUT_SEC=${GODOT_TIMEOUT_SEC:-300}" \
    -e "SKIP_WEB_DIST=${SKIP_WEB_DIST:-0}" \
    "${docker_env[@]}" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-linux-host.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
GDEXT_DIR="${PROJECT_DIR}/gdext/playhouse_stream"
GDEXT_BUILD_DIR="/tmp/playhouse_stream_build/release"
GDEXT_BIN_DIR="${GDEXT_DIR}/bin"
GDEXT_SO_NAME="libplayhouse_stream.linux.template_release.x86_64.so"
STAGE_DIR="/workspace/.temp/build/linux-host"
STAGE_LIB_DIR="${STAGE_DIR}/lib"
ARTIFACTS_DIR="/workspace/.temp/artifacts"
GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

runtime_cfg_file="${PROJECT_DIR}/assets/config/runtime_config.json"
runtime_cfg_backup=""
cleanup() {
  if [[ -n "${runtime_cfg_backup}" && -f "${runtime_cfg_backup}" ]]; then
    cp "${runtime_cfg_backup}" "${runtime_cfg_file}"
    rm -f "${runtime_cfg_backup}"
  fi
}
trap cleanup EXIT

fb_api_key="${PLAYHOUSE_FIREBASE_API_KEY:-${VITE_FIREBASE_API_KEY:-}}"
fb_project_id="${PLAYHOUSE_FIREBASE_PROJECT_ID:-${VITE_FIREBASE_PROJECT_ID:-}}"
fb_auth_domain="${PLAYHOUSE_FIREBASE_AUTH_DOMAIN:-${VITE_FIREBASE_AUTH_DOMAIN:-}}"
fb_app_id="${PLAYHOUSE_FIREBASE_APP_ID:-${VITE_FIREBASE_APP_ID:-}}"
remote_base_url="${PLAYHOUSE_REMOTE_BASE_URL:-}"
if [[ -n "${fb_api_key}" || -n "${fb_project_id}" || -n "${fb_auth_domain}" || -n "${fb_app_id}" || -n "${remote_base_url}" ]]; then
  mkdir -p "$(dirname "${runtime_cfg_file}")"
  if [[ -f "${runtime_cfg_file}" ]]; then
    runtime_cfg_backup="$(mktemp /tmp/playhouse-runtime-config-XXXXXX.json)"
    cp "${runtime_cfg_file}" "${runtime_cfg_backup}"
  fi
  python3 - "${runtime_cfg_file}" "${fb_api_key}" "${fb_project_id}" "${fb_auth_domain}" "${fb_app_id}" "${remote_base_url}" <<'PY'
import json
import os
import sys

cfg_path, api_key, project_id, auth_domain, app_id, remote_url = sys.argv[1:7]
payload = {}
if os.path.isfile(cfg_path):
    try:
        with open(cfg_path, "r", encoding="utf-8") as fh:
            loaded = json.load(fh)
            if isinstance(loaded, dict):
                payload = loaded
    except Exception:
        payload = {}

if api_key.strip():
    payload["firebaseApiKey"] = api_key.strip()
if project_id.strip():
    payload["firebaseProjectId"] = project_id.strip()
if auth_domain.strip():
    payload["firebaseAuthDomain"] = auth_domain.strip()
if app_id.strip():
    payload["firebaseAppId"] = app_id.strip()
if remote_url.strip():
    payload["remoteBaseUrl"] = remote_url.strip()

with open(cfg_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  echo "==> Injected Firebase/remote config into ${runtime_cfg_file} (will restore on exit)."
fi

echo "==> 1/5 Building playhouse_stream C++ GDExtension (Release)..."
mkdir -p "${GDEXT_BUILD_DIR}" "${GDEXT_BIN_DIR}"
cmake -S "${GDEXT_DIR}" -B "${GDEXT_BUILD_DIR}" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DGODOTCPP_TARGET=template_release \
  -DGODOT_CPP_DIR="${GODOT_CPP_DIR:-/opt/deps/godot-cpp}" \
  -DLIBDATACHANNEL_DIR="${LIBDATACHANNEL_DIR:-/opt/deps/libdatachannel}" \
  -DPLAYHOUSE_BUILD_TESTS=ON
cmake --build "${GDEXT_BUILD_DIR}" --parallel

echo "==> Running C++ GDExtension tests..."
ctest --test-dir "${GDEXT_BUILD_DIR}" --output-on-failure

rm -f "${GDEXT_BIN_DIR}/libplayhouse_stream.linux.x86_64.so"
BUILT_SO="$(find "${GDEXT_BUILD_DIR}" "${GDEXT_BIN_DIR}" -maxdepth 3 -name "${GDEXT_SO_NAME}" -type f | head -n 1 || true)"
if [[ -z "${BUILT_SO}" ]]; then
  echo "ERROR: Failed to locate built ${GDEXT_SO_NAME}" >&2
  exit 1
fi
TARGET_SO="${GDEXT_BIN_DIR}/${GDEXT_SO_NAME}"
if [[ "$(readlink -f "${BUILT_SO}")" != "$(readlink -f "${TARGET_SO}")" ]]; then
  cp -f "${BUILT_SO}" "${TARGET_SO}"
fi

echo "==> 2/5 Importing Godot project & exporting Linux PC Host..."
rm -f "${GDEXT_DIR}/.gdignore"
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
cp -f "${GDEXT_BIN_DIR}/${GDEXT_SO_NAME}" "${STAGE_DIR}/${GDEXT_SO_NAME}"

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

bundle_deps "${STAGE_DIR}/${GDEXT_SO_NAME}"
if command -v patchelf >/dev/null 2>&1; then
  # Scope bundled $ORIGIN/lib RPATH to the GDExtension only so container font/system libs
  # do not shadow host glibc/fontconfig on the Godot host executable.
  patchelf --set-rpath '$ORIGIN/lib:$ORIGIN' "${STAGE_DIR}/${GDEXT_SO_NAME}"
  for bundled_so in "${STAGE_LIB_DIR}"/*.so*; do
    if [[ -f "${bundled_so}" ]]; then
      patchelf --set-rpath '$ORIGIN' "${bundled_so}" || true
    fi
  done
fi

echo "==> 4/5 Bundling React .temp/dist/ & launcher wrapper..."
if [[ "${SKIP_WEB_DIST:-0}" != "1" && -d /workspace/.temp/dist ]]; then
  cp -r /workspace/.temp/dist "${STAGE_DIR}/dist"
elif [[ "${SKIP_WEB_DIST:-0}" != "1" ]]; then
  echo "WARN: /workspace/.temp/dist not found; run 'npm run build' on the host before packaging to embed Web Receiver/Studio assets." >&2
fi

cat > "${STAGE_DIR}/run-playhouse-host.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "${DIR}/playhouse-host.x86_64" --host-stream --static-dir="${DIR}/dist" "$@"
EOF
chmod +x "${STAGE_DIR}/run-playhouse-host.sh" "${STAGE_DIR}/playhouse-host.x86_64"

echo "==> 5/5 Packaging .temp/artifacts/${ARCHIVE_NAME}..."
mkdir -p "${ARTIFACTS_DIR}"
rm -f "${ARTIFACTS_DIR}/${ARCHIVE_NAME}"
tar -C "${STAGE_DIR}/.." -czf "${ARTIFACTS_DIR}/${ARCHIVE_NAME}" "$(basename "${STAGE_DIR}")"
echo "==> Packaged Linux PC Host successfully: ${ARTIFACTS_DIR}/${ARCHIVE_NAME} ($(du -h "${ARTIFACTS_DIR}/${ARCHIVE_NAME}" | cut -f1))"
