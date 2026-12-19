#!/usr/bin/env bash
set -euo pipefail

TARGET="all"
OUT_DIR="/out"
GODOT_DIR="/src/godot"
CUSTOM_PY_SRC="/opt/playhouse-builder/custom.py"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      TARGET="${2:?Missing value for --target}"
      shift 2
      ;;
    --out)
      OUT_DIR="${2:?Missing value for --out}"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ "${TARGET}" != "all" && "${TARGET}" != "web" && "${TARGET}" != "android" ]]; then
  echo "Invalid --target '${TARGET}'. Expected web, android, or all." >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"
cd "${GODOT_DIR}"

# Filter custom.py against `scons --help` so unsupported flags in 4.4.1-stable
# are warned & skipped, and supported subsystem disable_* flags are enabled.
python3 - "${CUSTOM_PY_SRC}" "${GODOT_DIR}/custom.py" <<'PYEOF'
import re
import subprocess
import sys

src_path, dst_path = sys.argv[1], sys.argv[2]
help_out = subprocess.check_output(["scons", "--help"], text=True, stderr=subprocess.STDOUT)
valid_keys = set(re.findall(r"^([a-zA-Z0-9_]+):", help_out, re.MULTILINE))

kept_lines = []
with open(src_path, "r", encoding="utf-8") as f:
    for raw_line in f:
        stripped = raw_line.strip()
        if not stripped or stripped.startswith("#"):
            kept_lines.append(raw_line)
            continue
        m = re.match(r"^([a-zA-Z0-9_]+)\s*=", stripped)
        if not m:
            kept_lines.append(raw_line)
            continue
        key = m.group(1)
        if key in valid_keys:
            kept_lines.append(raw_line)
        else:
            print(f"[compile-templates] Skipping unsupported SCons option: {key}", flush=True)

extra_flags = [
    ("disable_physics_2d", '"yes"'),
    ("disable_physics_3d", '"yes"'),
    ("disable_navigation_2d", '"yes"'),
    ("disable_navigation_3d", '"yes"'),
    ("disable_xr", '"yes"'),
]
existing_text = "".join(kept_lines)
kept_lines.append("\n# Auto-detected subsystem disable flags\n")
for key, val in extra_flags:
    if key in valid_keys and not re.search(rf"^{key}\s*=", existing_text, re.MULTILINE):
        kept_lines.append(f"{key} = {val}\n")
        print(f"[compile-templates] Enabled {key} = {val}", flush=True)

with open(dst_path, "w", encoding="utf-8") as f:
    f.writelines(kept_lines)
PYEOF

JOBS="$(nproc)"
echo "==> Building stripped Godot 4.4.1-stable templates (target=${TARGET}, jobs=${JOBS})"

BUILD_PROFILE="/opt/playhouse-builder/playhouse.build"

if [[ "${TARGET}" == "web" || "${TARGET}" == "all" ]]; then
  echo "==> Compiling Web (wasm32, nothreads, template_release, optimize=size, build_profile)..."
  set +u
  # shellcheck disable=SC1091
  source /opt/emsdk/emsdk_env.sh
  set -u
  scons platform=web target=template_release threads=no dlink_enabled=no \
    optimize=size module_glslang_enabled=no \
    build_profile="${BUILD_PROFILE}" -j"${JOBS}"
  cp -f "${GODOT_DIR}/bin/godot.web.template_release.wasm32.nothreads.zip" "${OUT_DIR}/web_nothreads_release.zip"
  ls -lh "${OUT_DIR}/web_nothreads_release.zip"
fi

if [[ "${TARGET}" == "android" || "${TARGET}" == "all" ]]; then
  echo "==> Compiling Android arm64 (template_release, optimize=speed, swappy=yes, build_profile)..."
  scons platform=android target=template_release arch=arm64 \
    optimize=speed swappy=yes \
    build_profile="${BUILD_PROFILE}" -j"${JOBS}"
  echo "==> Compiling Android arm32 (template_release, optimize=speed, swappy=yes, build_profile)..."
  scons platform=android target=template_release arch=arm32 \
    optimize=speed swappy=yes \
    build_profile="${BUILD_PROFILE}" -j"${JOBS}"
  echo "==> Packaging Android release template via Gradle..."
  pushd "${GODOT_DIR}/platform/android/java" >/dev/null
  ./gradlew generateGodotTemplates
  popd >/dev/null
  cp -f "${GODOT_DIR}/bin/android_release.apk" "${OUT_DIR}/android_release.apk"
  ls -lh "${OUT_DIR}/android_release.apk"
fi

echo "4.4.1.stable" > "${OUT_DIR}/version.txt"

python3 - "${OUT_DIR}" "${GODOT_DIR}/custom.py" "${BUILD_PROFILE}" <<'PYEOF'
import hashlib
import json
import os
import sys

out_dir, custom_py, build_profile = sys.argv[1], sys.argv[2], sys.argv[3]

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()

manifest = {
    "godotVersion": "4.4.1.stable",
    "customPySha256": sha256_file(custom_py),
    "playhouseBuildSha256": sha256_file(build_profile),
    "artifacts": {},
}
for name in ("web_nothreads_release.zip", "android_release.apk"):
    p = os.path.join(out_dir, name)
    if os.path.isfile(p):
        manifest["artifacts"][name] = {
            "bytes": os.path.getsize(p),
            "sha256": sha256_file(p),
        }

with open(os.path.join(out_dir, "template-manifest.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2)
    f.write("\n")
PYEOF

echo "==> Stripped templates ready in ${OUT_DIR}:"
ls -lh "${OUT_DIR}"
