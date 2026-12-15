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
    PLAYHOUSE_FIREBASE_API_KEY \
    PLAYHOUSE_FIREBASE_PROJECT_ID \
    PLAYHOUSE_REMOTE_BASE_URL \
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

  exec docker run --rm --init \
    "${docker_args[@]}" \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-apk.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

export GODOT_ANDROID_SDK_PATH="${GODOT_ANDROID_SDK_PATH:-/opt/android-sdk}"
export ANDROID_HOME="${ANDROID_HOME:-${GODOT_ANDROID_SDK_PATH}}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME}}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"

temp_keystore_dir=""
cleanup() {
  if [[ -n "${temp_keystore_dir}" && -d "${temp_keystore_dir}" ]]; then
    rm -rf "${temp_keystore_dir}"
  fi
}
trap cleanup EXIT

ks_path="${ANDROID_KEYSTORE_PATH:-}"
ks_pass="${ANDROID_KEYSTORE_PASS:-}"
ks_alias="${ANDROID_KEY_ALIAS:-}"
key_pass="${ANDROID_KEY_PASS:-}"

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
  echo "==> Using provided Android signing keystore (${ks_path}, alias=${ks_alias})."
else
  temp_keystore_dir="$(mktemp -d /tmp/playhouse-keystore-XXXXXX)"
  ks_path="${temp_keystore_dir}/release.jks"
  ks_pass="playhouse-temp-pass"
  ks_alias="playhouse"
  key_pass="playhouse-temp-pass"
  echo "==> Generating temporary PKCS12 signing keystore via keytool..."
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

export ANDROID_KEYSTORE_PATH="${ks_path}"
export ANDROID_KEYSTORE_PASS="${ks_pass}"
export ANDROID_KEY_ALIAS="${ks_alias}"
export ANDROID_KEY_PASS="${key_pass}"

export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${ks_path}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${ks_alias}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${ks_pass}"

if [[ -n "${PLAYHOUSE_FIREBASE_API_KEY:-}" || -n "${PLAYHOUSE_FIREBASE_PROJECT_ID:-}" || -n "${PLAYHOUSE_REMOTE_BASE_URL:-}" ]]; then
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
}
with open(config_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY
  echo "==> Wrote runtime config to ${config_file}."
fi

APK_OUTPUT="/workspace/playhouse-tv.apk"
rm -f "${APK_OUTPUT}"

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
