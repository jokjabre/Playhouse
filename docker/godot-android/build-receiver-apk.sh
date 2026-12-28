#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"
APK_NAME="${RECEIVER_APK_NAME:-playhouse-receiver.apk}"
APK_NAME="$(basename "${APK_NAME}")"

# Re-exec inside the pinned Docker toolchain unless already inside a container (or opted into host Gradle).
# GitHub Actions ubuntu-latest pre-installs Gradle and Android SDK, which previously bypassed Docker
# and failed on hardcoded /workspace paths.
in_pinned_container="0"
if [[ "${PLAYHOUSE_IN_DOCKER:-0}" == "1" ]] || { [[ -x /opt/gradle/gradle-8.7/bin/gradle ]] && [[ -x /opt/android-sdk/build-tools/34.0.0/apksigner ]]; }; then
  in_pinned_container="1"
fi

if [[ "${in_pinned_container}" != "1" ]] && \
   [[ "${PLAYHOUSE_USE_HOST_GRADLE:-0}" != "1" || ! -x "$(command -v gradle 2>/dev/null || true)" || ! -x "${ANDROID_HOME:-/opt/android-sdk}/build-tools/34.0.0/apksigner" ]]; then
  docker_args=(-e "PLAYHOUSE_IN_DOCKER=1")
  for var in \
    ANDROID_KEYSTORE_PASS \
    ANDROID_KEY_ALIAS \
    ANDROID_KEY_PASS \
    ANDROID_VERSION_CODE \
    ANDROID_VERSION_NAME \
    REQUIRE_PERSISTENT_KEYSTORE \
    RECEIVER_APK_NAME; do
    if [[ -n "${!var:-}" ]]; then
      docker_args+=(-e "${var}=${!var}")
    fi
  done

  if [[ -n "${ANDROID_KEYSTORE_PATH:-}" ]]; then
    if [[ ! -f "${ANDROID_KEYSTORE_PATH}" ]]; then
      echo "ERROR: ANDROID_KEYSTORE_PATH does not exist: ${ANDROID_KEYSTORE_PATH}" >&2
      exit 1
    fi
    host_ks_abs="$(cd "$(dirname "${ANDROID_KEYSTORE_PATH}")" && pwd)/$(basename "${ANDROID_KEYSTORE_PATH}")"
    docker_args+=(-v "${host_ks_abs}:/tmp/playhouse-receiver-signing.keystore:ro")
    docker_args+=(-e "ANDROID_KEYSTORE_PATH=/tmp/playhouse-receiver-signing.keystore")
  fi

  exec docker run --rm --init \
    "${docker_args[@]}" \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-receiver-apk.sh "$@"
fi

export ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME}}"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}"

APP_DIR="${REPO_ROOT}/apps/android-receiver"
if [[ ! -f "${APP_DIR}/settings.gradle.kts" ]]; then
  echo "ERROR: Android Receiver project not found at ${APP_DIR}" >&2
  exit 1
fi

temp_ks_dir=""
cleanup() {
  if [[ -n "${temp_ks_dir}" && -d "${temp_ks_dir}" ]]; then
    rm -rf "${temp_ks_dir}"
  fi
}
trap cleanup EXIT

ks_path="${ANDROID_KEYSTORE_PATH:-}"
ks_pass="${ANDROID_KEYSTORE_PASS:-}"
ks_alias="${ANDROID_KEY_ALIAS:-}"
key_pass="${ANDROID_KEY_PASS:-}"
require_persistent="${REQUIRE_PERSISTENT_KEYSTORE:-false}"

if [[ -n "${ks_path}" || -n "${ks_pass}" || -n "${ks_alias}" ]]; then
  if [[ -z "${ks_path}" || -z "${ks_pass}" || -z "${ks_alias}" || ! -f "${ks_path}" ]]; then
    echo "ERROR: ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASS, and ANDROID_KEY_ALIAS must all be valid." >&2
    exit 1
  fi
  export ANDROID_KEY_PASS="${key_pass:-${ks_pass}}"
  echo "==> Signing Receiver APK with persistent keystore (${ks_alias})."
else
  if [[ "${require_persistent}" == "true" || "${require_persistent}" == "1" ]]; then
    echo "ERROR: REQUIRE_PERSISTENT_KEYSTORE is enabled, but keystore env vars are missing." >&2
    exit 1
  fi
  temp_ks_dir="$(mktemp -d /tmp/playhouse-rx-ks-XXXXXX)"
  ks_path="${temp_ks_dir}/release.jks"
  ks_pass="playhouse-rx-temp"
  ks_alias="playhouse-receiver"
  keytool -genkeypair \
    -keystore "${ks_path}" \
    -storetype PKCS12 \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 \
    -alias "${ks_alias}" \
    -storepass "${ks_pass}" \
    -keypass "${ks_pass}" \
    -dname "CN=Playhouse Receiver, O=Playhouse, C=US" >/dev/null 2>&1
  export ANDROID_KEYSTORE_PATH="${ks_path}"
  export ANDROID_KEYSTORE_PASS="${ks_pass}"
  export ANDROID_KEY_ALIAS="${ks_alias}"
  export ANDROID_KEY_PASS="${ks_pass}"
  echo "==> Using temporary PKCS12 keystore (configure ANDROID_KEYSTORE_* secrets for in-place updates)."
fi

echo "==> Building signed universal 32/64-bit Playhouse Receiver APK..."
gradle --project-dir "${APP_DIR}" --no-daemon assembleRelease

BUILT_APK="${APP_DIR}/app/build/outputs/apk/release/app-release.apk"
if [[ ! -s "${BUILT_APK}" ]]; then
  echo "ERROR: Expected APK missing at ${BUILT_APK}" >&2
  exit 1
fi

ARTIFACTS_DIR="${REPO_ROOT}/.temp/artifacts"
mkdir -p "${ARTIFACTS_DIR}"
OUT_APK="${ARTIFACTS_DIR}/${APK_NAME}"
cp -f "${BUILT_APK}" "${OUT_APK}"
"${ANDROID_HOME}/build-tools/34.0.0/apksigner" verify --verbose --print-certs "${OUT_APK}"
echo "==> Built Receiver APK successfully: ${OUT_APK} ($(du -h "${OUT_APK}" | cut -f1))"
