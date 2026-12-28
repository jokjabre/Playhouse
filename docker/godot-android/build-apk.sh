#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1 || ! command -v keytool >/dev/null 2>&1; then
  docker_args=()
  for var in \
    ANDROID_KEYSTORE_PASS \
    ANDROID_KEY_ALIAS \
    ANDROID_KEY_PASS \
    ANDROID_VERSION_CODE \
    ANDROID_VERSION_NAME \
    ANDROID_PACKAGE_ID \
    ANDROID_APP_NAME \
    ANDROID_ABI \
    APK_OUTPUT_NAME \
    REQUIRE_PERSISTENT_KEYSTORE \
    PLAYHOUSE_FIREBASE_API_KEY \
    PLAYHOUSE_FIREBASE_PROJECT_ID \
    PLAYHOUSE_REMOTE_BASE_URL \
    PLAYHOUSE_RELEASE_CHANNEL \
    PLAYHOUSE_RELEASES_API_URL \
    PLAYHOUSE_FEATURE_FLAGS \
    PLAYHOUSE_USE_STRIPPED_TEMPLATES \
    GODOT_ANDROID_SDK_PATH \
    GODOT_TIMEOUT_SEC; do
    if [[ -n "${!var:-}" ]]; then
      docker_args+=(-e "${var}=${!var}")
    fi
  done

  if [[ -n "${ANDROID_KEYSTORE_PATH:-}" ]]; then
    if [[ ! -f "${ANDROID_KEYSTORE_PATH}" ]]; then
      echo "ERROR: ANDROID_KEYSTORE_PATH does not exist: ${ANDROID_KEYSTORE_PATH}" >&2
      exit 1
    fi
    host_keystore_abs="$(cd "$(dirname "${ANDROID_KEYSTORE_PATH}")" && pwd)/$(basename "${ANDROID_KEYSTORE_PATH}")"
    docker_args+=(-v "${host_keystore_abs}:/tmp/playhouse-signing.keystore:ro")
    docker_args+=(-e "ANDROID_KEYSTORE_PATH=/tmp/playhouse-signing.keystore")
  fi

  docker_vols=(-v "${REPO_ROOT}:/workspace")
  stripped_android_tpl="${SCRIPT_DIR}/.stripped-templates/android_release.apk"
  if [[ "${PLAYHOUSE_USE_STRIPPED_TEMPLATES:-0}" == "1" && -f "${stripped_android_tpl}" ]]; then
    echo "==> Using stripped Android export template (${stripped_android_tpl})"
    docker_vols+=(-v "${stripped_android_tpl}:/root/.local/share/godot/export_templates/4.4.1.stable/android_release.apk:ro")
  else
    echo "==> Using full standard Godot 4.4.1 Android export template (set PLAYHOUSE_USE_STRIPPED_TEMPLATES=1 to re-enable stripped templates)"
  fi

  exec docker run --rm --init \
    "${docker_args[@]}" \
    "${docker_vols[@]}" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-apk.sh "$@"
fi

stripped_android_tpl_in_container="/workspace/docker/godot-android/.stripped-templates/android_release.apk"
target_android_tpl="/root/.local/share/godot/export_templates/4.4.1.stable/android_release.apk"
if [[ "${PLAYHOUSE_USE_STRIPPED_TEMPLATES:-0}" == "1" && -f "${stripped_android_tpl_in_container}" ]] && ! cmp -s "${stripped_android_tpl_in_container}" "${target_android_tpl}" 2>/dev/null; then
  echo "==> Installing stripped Android export template into ${target_android_tpl}"
  cp -f "${stripped_android_tpl_in_container}" "${target_android_tpl}"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${SCRIPT_DIR}/gdext-guard.sh"

export GODOT_ANDROID_SDK_PATH="${GODOT_ANDROID_SDK_PATH:-/opt/android-sdk}"
export ANDROID_HOME="${ANDROID_HOME:-${GODOT_ANDROID_SDK_PATH}}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME}}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"

temp_keystore_dir=""
presets_backup=""
project_backup=""
cleanup() {
  playhouse_restore_stream_gdext
  if [[ -n "${presets_backup}" && -f "${presets_backup}" ]]; then
    cp "${presets_backup}" "${PROJECT_DIR}/export_presets.cfg"
    rm -f "${presets_backup}"
  fi
  if [[ -n "${project_backup}" && -f "${project_backup}" ]]; then
    cp "${project_backup}" "${PROJECT_DIR}/project.godot"
    rm -f "${project_backup}"
  fi
  if [[ -n "${temp_keystore_dir}" && -d "${temp_keystore_dir}" ]]; then
    rm -rf "${temp_keystore_dir}"
  fi
}
trap cleanup EXIT

ks_path="${ANDROID_KEYSTORE_PATH:-}"
ks_pass="${ANDROID_KEYSTORE_PASS:-}"
ks_alias="${ANDROID_KEY_ALIAS:-}"
key_pass="${ANDROID_KEY_PASS:-}"
require_persistent="${REQUIRE_PERSISTENT_KEYSTORE:-false}"
using_persistent_keystore="false"

if [[ -n "${ks_path}" || -n "${ks_pass}" || -n "${ks_alias}" || -n "${key_pass}" ]]; then
  if [[ -z "${ks_path}" || -z "${ks_pass}" || -z "${ks_alias}" ]]; then
    echo "ERROR: ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASS, and ANDROID_KEY_ALIAS must all be set when providing a release keystore." >&2
    exit 1
  fi
  if [[ ! -f "${ks_path}" ]]; then
    echo "ERROR: ANDROID_KEYSTORE_PATH file not found: ${ks_path}" >&2
    exit 1
  fi
  key_pass="${key_pass:-${ks_pass}}"
  if [[ "${key_pass}" != "${ks_pass}" ]]; then
    echo "WARNING: Godot 4 uses a single release keystore password (GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD). Use matching storepass/keypass (PKCS12) to avoid signing errors." >&2
  fi
  using_persistent_keystore="true"
  echo "==> Using persistent Android signing keystore (${ks_path}, alias=${ks_alias})."
else
  if [[ "${require_persistent}" == "true" || "${require_persistent}" == "1" ]]; then
    echo "ERROR: REQUIRE_PERSISTENT_KEYSTORE is enabled, but ANDROID_KEYSTORE_PATH / ANDROID_KEYSTORE_PASS / ANDROID_KEY_ALIAS are not configured." >&2
    echo "       Run ./scripts/generate-android-keystore.sh and configure the 4 GitHub Actions secrets first." >&2
    exit 1
  fi
  temp_keystore_dir="$(mktemp -d /tmp/playhouse-keystore-XXXXXX)"
  ks_path="${temp_keystore_dir}/release.jks"
  ks_pass="playhouse-temp-pass"
  ks_alias="playhouse"
  key_pass="playhouse-temp-pass"
  echo "==> Generating temporary PKCS12 signing keystore via keytool (updates will require uninstalling older APKs)..."
  keytool -genkeypair -v \
    -keystore "${ks_path}" \
    -storetype PKCS12 \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 \
    -alias "${ks_alias}" \
    -storepass "${ks_pass}" \
    -keypass "${key_pass}" \
    -dname "CN=Playhouse TV, O=Playhouse, C=US"
fi

# Verify keystore can be opened and display its SHA-256 signing fingerprint (no secrets printed)
cert_sha256="$(keytool -list -v -keystore "${ks_path}" -alias "${ks_alias}" -storepass "${ks_pass}" 2>/dev/null | awk -F'SHA256: ' '/SHA256:/{print $2; exit}')"
if [[ -z "${cert_sha256}" ]]; then
  echo "ERROR: Unable to read alias '${ks_alias}' from keystore '${ks_path}'. Verify ANDROID_KEYSTORE_PASS and ANDROID_KEY_ALIAS." >&2
  exit 1
fi
echo "==> Signing certificate SHA-256: ${cert_sha256} (persistent=${using_persistent_keystore})"

export ANDROID_KEYSTORE_PATH="${ks_path}"
export ANDROID_KEYSTORE_PASS="${ks_pass}"
export ANDROID_KEY_ALIAS="${ks_alias}"
export ANDROID_KEY_PASS="${key_pass}"

export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${ks_path}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${ks_alias}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${ks_pass}"

if [[ -n "${ANDROID_VERSION_CODE:-}" || -n "${ANDROID_VERSION_NAME:-}" || -n "${ANDROID_PACKAGE_ID:-}" || -n "${ANDROID_APP_NAME:-}" || -n "${ANDROID_ABI:-}" ]]; then
  presets_file="${PROJECT_DIR}/export_presets.cfg"
  project_file="${PROJECT_DIR}/project.godot"
  presets_backup="$(mktemp /tmp/playhouse-export-presets-XXXXXX.cfg)"
  project_backup="$(mktemp /tmp/playhouse-project-XXXXXX.godot)"
  cp "${presets_file}" "${presets_backup}"
  cp "${project_file}" "${project_backup}"
  python3 - \
    "${presets_file}" \
    "${project_file}" \
    "${ANDROID_VERSION_CODE:-}" \
    "${ANDROID_VERSION_NAME:-}" \
    "${ANDROID_PACKAGE_ID:-}" \
    "${ANDROID_APP_NAME:-}" \
    "${ANDROID_ABI:-}" <<'PY'
import re
import sys

presets_path, project_path, version_code, version_name, package_id, app_name, abi_mode = (
    sys.argv[1],
    sys.argv[2],
    sys.argv[3].strip(),
    sys.argv[4].strip(),
    sys.argv[5].strip(),
    sys.argv[6].strip(),
    sys.argv[7].strip().lower(),
)
with open(presets_path, "r", encoding="utf-8") as fh:
    content = fh.read()
with open(project_path, "r", encoding="utf-8") as pfh:
    proj_content = pfh.read()

if version_code:
    if not version_code.isdigit() or int(version_code) < 1:
        raise SystemExit(f"ERROR: ANDROID_VERSION_CODE must be a positive integer, got: {version_code!r}")
    content, count = re.subn(r'^version/code=\d+$', f'version/code={int(version_code)}', content, count=1, flags=re.MULTILINE)
    if count != 1:
        raise SystemExit("ERROR: Could not locate version/code in tv-godot/export_presets.cfg")

if version_name:
    safe_name = version_name.replace('"', "")
    content, count = re.subn(r'^version/name="[^"]*"$', f'version/name="{safe_name}"', content, count=1, flags=re.MULTILINE)
    if count != 1:
        raise SystemExit("ERROR: Could not locate version/name in tv-godot/export_presets.cfg")

    proj_content, pcount = re.subn(
        r'^config/version="[^"]*"$',
        f'config/version="{safe_name}"',
        proj_content,
        count=1,
        flags=re.MULTILINE,
    )
    if pcount == 0:
        proj_content, pcount = re.subn(
            r'^(config/name="[^"]*")$',
            f'\\1\nconfig/version="{safe_name}"',
            proj_content,
            count=1,
            flags=re.MULTILINE,
        )
    if pcount != 1:
        raise SystemExit("ERROR: Could not set config/version in tv-godot/project.godot")

if package_id:
    if not re.match(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$', package_id):
        raise SystemExit(f"ERROR: Invalid ANDROID_PACKAGE_ID: {package_id!r}")
    content, count = re.subn(
        r'^package/unique_name="[^"]*"$',
        f'package/unique_name="{package_id}"',
        content,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise SystemExit("ERROR: Could not locate package/unique_name in tv-godot/export_presets.cfg")

if app_name:
    safe_app = app_name.replace('"', "")
    content, count = re.subn(
        r'^package/name="[^"]*"$',
        f'package/name="{safe_app}"',
        content,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise SystemExit("ERROR: Could not locate package/name in tv-godot/export_presets.cfg")
    proj_content, pcount = re.subn(
        r'^config/name="[^"]*"$',
        f'config/name="{safe_app}"',
        proj_content,
        count=1,
        flags=re.MULTILINE,
    )
    if pcount != 1:
        raise SystemExit("ERROR: Could not locate config/name in tv-godot/project.godot")

if abi_mode:
    abi_map = {
        "universal": ("true", "true"),
        "arm64-v8a": ("true", "false"),
        "arm64": ("true", "false"),
        "armeabi-v7a": ("false", "true"),
        "armv7": ("false", "true"),
    }
    if abi_mode not in abi_map:
        raise SystemExit(
            f"ERROR: Invalid ANDROID_ABI {abi_mode!r}. Expected one of: universal, arm64-v8a, armeabi-v7a"
        )
    arm64_val, armv7_val = abi_map[abi_mode]
    content, c64 = re.subn(
        r'^architectures/arm64-v8a=(true|false)$',
        f'architectures/arm64-v8a={arm64_val}',
        content,
        count=1,
        flags=re.MULTILINE,
    )
    content, c32 = re.subn(
        r'^architectures/armeabi-v7a=(true|false)$',
        f'architectures/armeabi-v7a={armv7_val}',
        content,
        count=1,
        flags=re.MULTILINE,
    )
    if c64 != 1 or c32 != 1:
        raise SystemExit("ERROR: Could not locate architectures/arm64-v8a and architectures/armeabi-v7a in tv-godot/export_presets.cfg")

with open(presets_path, "w", encoding="utf-8") as fh:
    fh.write(content)
with open(project_path, "w", encoding="utf-8") as pfh:
    pfh.write(proj_content)
PY
  echo "==> Applied Android APK overrides: package=${ANDROID_PACKAGE_ID:-unchanged}, name=${ANDROID_APP_NAME:-unchanged}, abi=${ANDROID_ABI:-universal}, versionCode=${ANDROID_VERSION_CODE:-unchanged}, versionName=${ANDROID_VERSION_NAME:-unchanged}"
fi

if [[ -n "${PLAYHOUSE_FIREBASE_API_KEY:-}" || -n "${PLAYHOUSE_FIREBASE_PROJECT_ID:-}" || -n "${PLAYHOUSE_REMOTE_BASE_URL:-}" || -n "${ANDROID_VERSION_NAME:-}" || -n "${ANDROID_VERSION_CODE:-}" || -n "${PLAYHOUSE_RELEASE_CHANNEL:-}" || -n "${PLAYHOUSE_RELEASES_API_URL:-}" || -n "${PLAYHOUSE_FEATURE_FLAGS:-}" ]]; then
  config_dir="${PROJECT_DIR}/assets/config"
  config_file="${config_dir}/runtime_config.json"
  mkdir -p "${config_dir}"
  python3 - "${config_file}" <<'PY'
import json
import os
import sys

config_path = sys.argv[1]
payload = {
    "firebaseApiKey": os.environ.get("PLAYHOUSE_FIREBASE_API_KEY", "").strip(),
    "firebaseProjectId": os.environ.get("PLAYHOUSE_FIREBASE_PROJECT_ID", "").strip(),
    "remoteBaseUrl": os.environ.get("PLAYHOUSE_REMOTE_BASE_URL", "").strip(),
    "appVersion": os.environ.get("ANDROID_VERSION_NAME", "").strip(),
    "appVersionCode": os.environ.get("ANDROID_VERSION_CODE", "").strip(),
    "releaseChannel": os.environ.get("PLAYHOUSE_RELEASE_CHANNEL", "").strip(),
    "releasesApiUrl": os.environ.get("PLAYHOUSE_RELEASES_API_URL", "").strip(),
}
raw_flags = os.environ.get("PLAYHOUSE_FEATURE_FLAGS", "").strip()
if raw_flags:
    features = {}
    if raw_flags.startswith("{"):
        parsed = json.loads(raw_flags)
        if isinstance(parsed, dict):
            for k, v in parsed.items():
                features[str(k).strip()] = bool(v) if isinstance(v, bool) else str(v).strip().lower() in ("1", "true", "yes", "on")
    else:
        for pair in raw_flags.split(","):
            if "=" not in pair:
                continue
            k, v = pair.split("=", 1)
            key = k.strip()
            if key:
                features[key] = v.strip().lower() in ("1", "true", "yes", "on")
    if features:
        payload["features"] = features
with open(config_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  echo "==> Wrote runtime config to ${config_file}."
fi

apk_name="${APK_OUTPUT_NAME:-playhouse-tv.apk}"
apk_name="$(basename "${apk_name}")"
ARTIFACTS_DIR="/workspace/.temp/artifacts"
mkdir -p "${ARTIFACTS_DIR}"
APK_OUTPUT="${ARTIFACTS_DIR}/${apk_name}"
rm -f "${APK_OUTPUT}" "${APK_OUTPUT}.idsig"

if [[ ! -f /root/.local/share/godot/keystores/debug.keystore ]]; then
  mkdir -p /root/.local/share/godot/keystores
  keytool -genkeypair \
    -keystore /root/.local/share/godot/keystores/debug.keystore \
    -storepass android \
    -keypass android \
    -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 >/dev/null 2>&1
fi

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

playhouse_disable_stream_gdext "${PROJECT_DIR}"

echo "==> Importing Godot project (${PROJECT_DIR})..."
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import

echo "==> Exporting Android TV release APK to ${APK_OUTPUT}..."
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --export-release "Android TV" "${APK_OUTPUT}"

if [[ ! -s "${APK_OUTPUT}" ]]; then
  echo "ERROR: Export completed but ${APK_OUTPUT} is missing or empty." >&2
  exit 1
fi

echo "==> Built APK successfully: ${APK_OUTPUT} ($(wc -c < "${APK_OUTPUT}") bytes)"
