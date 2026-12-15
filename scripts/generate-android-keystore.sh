#!/usr/bin/env bash
set -euo pipefail

# Generates a persistent PKCS12 Android release keystore OUTSIDE the repository
# so future playhouse-tv.apk releases update in-place without uninstalling.
#
# Usage:
#   ./scripts/generate-android-keystore.sh [output-path] [alias]
#
# Defaults:
#   output-path: $HOME/.playhouse-android/playhouse-release.jks
#   alias:       playhouse-release

OUT_PATH="${1:-${HOME}/.playhouse-android/playhouse-release.jks}"
KEY_ALIAS="${2:-playhouse-release}"
OUT_DIR="$(dirname "${OUT_PATH}")"
OUT_BASE="$(basename "${OUT_PATH}")"
B64_PATH="${OUT_PATH}.base64.txt"

if [[ -e "${OUT_PATH}" ]]; then
  echo "ERROR: Keystore already exists at ${OUT_PATH}" >&2
  echo "       Remove it or pass a different output path to avoid overwriting your signing key." >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"
chmod 700 "${OUT_DIR}"

# Generate a strong password if none is supplied via env (PKCS12 uses one password for store & key)
KS_PASS="${ANDROID_KEYSTORE_PASS:-}"
if [[ -z "${KS_PASS}" ]]; then
  if command -v openssl >/dev/null 2>&1; then
    KS_PASS="$(openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 24)"
  else
    KS_PASS="$(python3 -c 'import secrets, string; a=string.ascii_letters+string.digits; print("".join(secrets.choice(a) for _ in range(24)))')"
  fi
fi

DNAME="${ANDROID_KEYSTORE_DNAME:-CN=Playhouse TV, O=Playhouse, C=US}"

if command -v keytool >/dev/null 2>&1; then
  keytool -genkeypair -v \
    -keystore "${OUT_PATH}" \
    -storetype PKCS12 \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 \
    -alias "${KEY_ALIAS}" \
    -storepass "${KS_PASS}" \
    -keypass "${KS_PASS}" \
    -dname "${DNAME}" >/dev/null
  CERT_SHA256="$(keytool -list -v -keystore "${OUT_PATH}" -alias "${KEY_ALIAS}" -storepass "${KS_PASS}" | awk -F'SHA256: ' '/SHA256:/{print $2; exit}')"
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-eclipse-temurin:17-jdk}"
  docker run --rm --user "$(id -u):$(id -g)" -v "${OUT_DIR}:/keys" "${IMAGE_NAME}" keytool -genkeypair -v \
    -keystore "/keys/${OUT_BASE}" \
    -storetype PKCS12 \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 \
    -alias "${KEY_ALIAS}" \
    -storepass "${KS_PASS}" \
    -keypass "${KS_PASS}" \
    -dname "${DNAME}" >/dev/null
  CERT_SHA256="$(docker run --rm --user "$(id -u):$(id -g)" -v "${OUT_DIR}:/keys" "${IMAGE_NAME}" keytool -list -v -keystore "/keys/${OUT_BASE}" -alias "${KEY_ALIAS}" -storepass "${KS_PASS}" | awk -F'SHA256: ' '/SHA256:/{print $2; exit}')"
else
  echo "ERROR: Neither 'keytool' (JDK) nor Docker is installed. Install OpenJDK 17+ or Docker and re-run." >&2
  exit 1
fi

chmod 600 "${OUT_PATH}"
base64 < "${OUT_PATH}" | tr -d '\r\n' > "${B64_PATH}"
chmod 600 "${B64_PATH}"

cat <<EOF

==> Persistent Android release keystore created!
    Keystore file: ${OUT_PATH}
    Base64 file:   ${B64_PATH}
    Certificate:   SHA-256 ${CERT_SHA256}

Add these 4 repository secrets on GitHub:
  Settings -> Secrets and variables -> Actions -> Secrets -> New repository secret

  1. ANDROID_KEYSTORE_BASE64  = (contents of ${B64_PATH})
  2. ANDROID_KEYSTORE_PASS    = ${KS_PASS}
  3. ANDROID_KEY_ALIAS        = ${KEY_ALIAS}
  4. ANDROID_KEY_PASS         = ${KS_PASS}

IMPORTANT:
  - Back up ${OUT_PATH} and the password in a password manager.
  - NEVER commit ${OUT_PATH} or ${B64_PATH} into git.
  - You can delete ${B64_PATH} after pasting it into GitHub Secrets.
EOF
