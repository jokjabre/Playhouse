#!/usr/bin/env bash
# Idempotent non-root bootstrap for ephemeral Linux sandboxes (Debian Bookworm).
# Installs Xvfb + Mesa llvmpipe (OpenGL3 / gl_compatibility) + Vulkan/Lavapipe
# libraries into /tmp/localroot, patches Xvfb's xkbcomp lookup path, ensures
# Godot 4.4.1 is available, and generates /tmp/localroot/xvfb-godot.sh for real
# 3D screenshot and Movie Maker video capture without root or Docker.
#
# Usage:
#   bash scripts/setup-cloud-env.sh                # install if missing
#   bash scripts/setup-cloud-env.sh --with-web     # also ensure Godot Web templates
#   bash scripts/setup-cloud-env.sh --force        # reinstall /tmp/localroot packages
#   bash scripts/setup-cloud-env.sh --check        # report tool readiness only
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

LOCALROOT="${GIS_LOCALROOT:-/tmp/localroot}"
XKB_SHIM_DIR="/tmp/xkb"
GODOT_VERSION="4.4.1"
GODOT_BIN_DIR="${GIS_GODOT_BIN_DIR:-/tmp/godot-bin}"
GODOT_BIN="${GODOT_BIN_DIR}/godot"
GODOT_XDG_DATA_HOME="${GIS_GODOT_XDG_DATA_HOME:-/tmp/godot-xdg}"
WRAPPER_PATH="${LOCALROOT}/xvfb-godot.sh"

CHECK_ONLY=0
FORCE=0
WITH_WEB=0

for arg in "$@"; do
  case "${arg}" in
    --check) CHECK_ONLY=1 ;;
    --force) FORCE=1 ;;
    --with-web) WITH_WEB=1 ;;
    -h|--help)
      sed -n '2,12p' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown argument: ${arg}" >&2
      exit 1
      ;;
  esac
done

check_status() {
  local ok=0
  local missing=0
  check_item() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
      echo "  [OK]      ${label}"
      ok=$((ok + 1))
    else
      echo "  [MISSING] ${label}"
      missing=$((missing + 1))
    fi
  }
  echo "==> Cloud render environment status (LOCALROOT=${LOCALROOT})"
  check_item "Godot ${GODOT_VERSION} (${GODOT_BIN})" test -x "${GODOT_BIN}"
  check_item "Xvfb (${LOCALROOT}/usr/bin/Xvfb)" test -x "${LOCALROOT}/usr/bin/Xvfb"
  check_item "xkbcomp shim (${XKB_SHIM_DIR}/xkbcomp)" test -x "${XKB_SHIM_DIR}/xkbcomp"
  check_item "Mesa OpenGL3 (libGLX_mesa.so.0)" test -f "${LOCALROOT}/usr/lib/x86_64-linux-gnu/libGLX_mesa.so.0"
  check_item "Mesa Vulkan Lavapipe (libvulkan_lvp.so)" test -f "${LOCALROOT}/usr/lib/x86_64-linux-gnu/libvulkan_lvp.so"
  check_item "Wrapper script (${WRAPPER_PATH})" test -x "${WRAPPER_PATH}"
  check_item "ffmpeg" command -v ffmpeg
  check_item "dpkg-deb" command -v dpkg-deb
  check_item "python3" command -v python3
  check_item "node" command -v node
  if [[ "${WITH_WEB}" -eq 1 ]]; then
    check_item "Godot Web export templates" test -f "${GODOT_XDG_DATA_HOME}/godot/export_templates/${GODOT_VERSION}.stable/web_nothreads_release.zip"
  fi
  echo "==> ${ok} ready, ${missing} missing"
  return "${missing}"
}

ensure_godot() {
  if [[ -x "${GODOT_BIN}" && "${FORCE}" -eq 0 ]]; then
    echo "==> Godot ${GODOT_VERSION} already present at ${GODOT_BIN}"
    return 0
  fi
  local tmp_dir
  tmp_dir="$(mktemp -d /tmp/gis-godot-bin.XXXXXX)"
  echo "==> Downloading Godot ${GODOT_VERSION}-stable Linux binary..."
  mkdir -p "${GODOT_BIN_DIR}"
  curl -fsSL \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" \
    -o "${tmp_dir}/godot.zip"
  unzip -q "${tmp_dir}/godot.zip" -d "${tmp_dir}/extract"
  mv "${tmp_dir}/extract/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "${GODOT_BIN}"
  chmod +x "${GODOT_BIN}"
  rm -rf "${tmp_dir}"
}

ensure_web_templates() {
  local tpl_dir="${GODOT_XDG_DATA_HOME}/godot/export_templates/${GODOT_VERSION}.stable"
  if [[ -f "${tpl_dir}/web_nothreads_release.zip" && -f "${tpl_dir}/version.txt" && "${FORCE}" -eq 0 ]]; then
    echo "==> Godot Web export templates already present at ${tpl_dir}"
    return 0
  fi
  local tmp_dir
  tmp_dir="$(mktemp -d /tmp/gis-godot-tpl.XXXXXX)"
  echo "==> Downloading Godot ${GODOT_VERSION}-stable Web export templates..."
  mkdir -p "${tpl_dir}"
  curl -fsSL \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" \
    -o "${tmp_dir}/templates.tpz"
  unzip -q "${tmp_dir}/templates.tpz" "templates/web_nothreads_*" "templates/version.txt" -d "${tmp_dir}/extract"
  mv "${tmp_dir}/extract/templates/"* "${tpl_dir}/"
  rm -rf "${tmp_dir}"
}

install_graphics_deps() {
  if [[ ! -f /var/lib/dpkg/status ]] || ! command -v apt-get >/dev/null 2>&1 || ! command -v dpkg-deb >/dev/null 2>&1; then
    echo "ERROR: scripts/setup-cloud-env.sh only supports Debian/Ubuntu no-Docker cloud sandboxes (requires /var/lib/dpkg/status, apt-get, and dpkg-deb)." >&2
    echo "On a local Linux workstation, either start Docker or render using native display / xvfb-run (see ./scripts/detect-env.sh)." >&2
    exit 1
  fi

  if [[ "${FORCE}" -eq 0 && -x "${LOCALROOT}/usr/bin/Xvfb" && -f "${LOCALROOT}/usr/lib/x86_64-linux-gnu/libGLX_mesa.so.0" ]]; then
    echo "==> Xvfb and Mesa libs already installed in ${LOCALROOT}"
    return 0
  fi

  local apt_work="/tmp/apt-cloud-env"
  rm -rf "${apt_work}"
  mkdir -p "${apt_work}/state/lists/partial" "${apt_work}/cache/archives/partial" "${apt_work}/status" "${LOCALROOT}"
  : > "${apt_work}/empty.list"
  cp /var/lib/dpkg/status "${apt_work}/status/status"

  # Prefer Debian Bookworm sources exclusively when present so libc6/libdrm2 match the host.
  local source_parts="/etc/apt/sources.list.d"
  local source_list="${apt_work}/empty.list"
  if [[ ! -f /etc/apt/sources.list.d/debian.sources && -f /etc/apt/sources.list ]]; then
    source_list="/etc/apt/sources.list"
  fi

  local apt_opts=(
    -o "Dir::State=${apt_work}/state"
    -o "Dir::State::status=${apt_work}/status/status"
    -o "Dir::Cache=${apt_work}/cache"
    -o "Dir::Etc::sourcelist=${source_list}"
    -o "Dir::Etc::sourceparts=${source_parts}"
    -o "APT::Get::AllowUnauthenticated=false"
  )

  echo "==> Updating isolated APT package lists..."
  apt-get "${apt_opts[@]}" update >/dev/null 2>&1 || true

  echo "==> Downloading Xvfb + Mesa OpenGL3 (llvmpipe) + Vulkan/Lavapipe packages..."
  apt-get "${apt_opts[@]}" install -y --download-only --no-install-recommends \
    xvfb x11-xkb-utils xkb-data \
    libgl1 libglx0 libglx-mesa0 libegl1 libegl-mesa0 libgbm1 \
    libvulkan1 mesa-vulkan-drivers \
    libxcursor1 libxinerama1 libxfont2 libunwind8 libxkbfile1

  echo "==> Extracting packages into ${LOCALROOT}..."
  local deb
  for deb in "${apt_work}"/cache/archives/*.deb; do
    dpkg-deb -x "${deb}" "${LOCALROOT}"
  done
  rm -rf "${apt_work}"
}

configure_shims_and_wrapper() {
  # Symlink xkbcomp into a fixed 8-byte path so patched Xvfb invokes it without root.
  mkdir -p "${XKB_SHIM_DIR}"
  if [[ -x "${LOCALROOT}/usr/bin/xkbcomp" ]]; then
    ln -sf "${LOCALROOT}/usr/bin/xkbcomp" "${XKB_SHIM_DIR}/xkbcomp"
  fi

  # Patch Xvfb's compiled-in "/usr/bin\0" xkbcomp directory to "/tmp/xkb\0" (same length).
  if [[ -x "${LOCALROOT}/usr/bin/Xvfb" ]]; then
    LOCALROOT="${LOCALROOT}" XKB_SHIM_DIR="${XKB_SHIM_DIR}" python3 - <<'PY'
import os
p = os.path.join(os.environ["LOCALROOT"], "usr/bin/Xvfb")
target = os.environ["XKB_SHIM_DIR"].encode("ascii") + b"\x00"
old = b"/usr/bin\x00"
assert len(target) == len(old), f"Replacement path must be 8 bytes, got {len(target)-1}"
data = open(p, "rb").read()
if data.count(old) == 1:
    open(p, "wb").write(data.replace(old, target, 1))
    print("==> Patched Xvfb xkbcomp lookup path ->", os.environ["XKB_SHIM_DIR"])
elif data.count(target) >= 1:
    print("==> Xvfb xkbcomp lookup path already patched")
else:
    raise SystemExit("ERROR: Expected '/usr/bin\\0' not found in Xvfb binary")
PY
  fi

  # Point Lavapipe Vulkan ICD JSON at LOCALROOT.
  local lvp_icd="${LOCALROOT}/usr/share/vulkan/icd.d/lvp_icd.x86_64.json"
  if [[ -f "${lvp_icd}" ]]; then
    sed -i "s|/usr/lib/x86_64-linux-gnu/libvulkan_lvp.so|${LOCALROOT}/usr/lib/x86_64-linux-gnu/libvulkan_lvp.so|g" "${lvp_icd}"
  fi

  # Generate reusable Xvfb + Godot OpenGL3 (gl_compatibility) runner wrapper.
  cat > "${WRAPPER_PATH}" <<EOF
#!/usr/bin/env bash
set -euo pipefail
LOCALROOT="\${GIS_LOCALROOT:-${LOCALROOT}}"
GODOT_BIN="\${GIS_GODOT_BIN:-${GODOT_BIN}}"
DISP="\${GIS_XVFB_DISPLAY:-:98}"
RES="\${GIS_XVFB_RES:-960x540}"
export LD_LIBRARY_PATH="\${LOCALROOT}/usr/lib/x86_64-linux-gnu\${LD_LIBRARY_PATH:+:\${LD_LIBRARY_PATH}}"
export PATH="\${LOCALROOT}/usr/bin:\${PATH}"
export LIBGL_DRIVERS_PATH="\${LOCALROOT}/usr/lib/x86_64-linux-gnu/dri:/usr/lib/x86_64-linux-gnu/dri"
export LIBGL_ALWAYS_SOFTWARE=1
"\${LOCALROOT}/usr/bin/Xvfb" "\${DISP}" -screen 0 "\${RES}x24" -nolisten tcp >/tmp/xvfb_run.log 2>&1 &
XPID=\$!
trap "kill \${XPID} 2>/dev/null || true" EXIT
sleep 1
DISPLAY="\${DISP}" "\${GODOT_BIN}" \\
  --rendering-driver opengl3 \\
  --rendering-method gl_compatibility \\
  --audio-driver Dummy \\
  --resolution "\${RES}" \\
  "\$@"
EOF
  chmod +x "${WRAPPER_PATH}"
  echo "==> Wrote wrapper: ${WRAPPER_PATH}"
}

if [[ "${CHECK_ONLY}" -eq 1 ]]; then
  check_status
  exit $?
fi

ensure_godot
if [[ "${WITH_WEB}" -eq 1 ]]; then
  ensure_web_templates
fi
install_graphics_deps
configure_shims_and_wrapper

echo ""
check_status || true
echo ""
echo "Quick usage:"
echo "  Screenshots: ${WRAPPER_PATH} --path tv-godot -s /path/to/capture.gd"
echo "  Movie Maker: ${WRAPPER_PATH} --path tv-godot --fixed-fps 15 --quit-after 60 --write-movie /tmp/out.avi"
echo "  Convert MP4: ffmpeg -y -i /tmp/out.avi -c:v libx264 -pix_fmt yuv420p -movflags +faststart /tmp/out.mp4"
echo "  Note: OpenGL3 (llvmpipe) matches WebGL2 and avoids Debian 12 Mesa 22.3.6 Lavapipe's LLVM 15 crash."
