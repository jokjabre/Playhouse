#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1; then
  docker_env=()
  docker_vols=(-v "${REPO_ROOT}:/workspace")
  for var in \
    GODOT_TIMEOUT_SEC \
    PLAYHOUSE_USE_STRIPPED_TEMPLATES \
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
  stripped_web_tpl="${SCRIPT_DIR}/.stripped-templates/web_nothreads_release.zip"
  if [[ "${PLAYHOUSE_USE_STRIPPED_TEMPLATES:-0}" == "1" && -f "${stripped_web_tpl}" ]]; then
    echo "==> Using stripped Web export template (${stripped_web_tpl})"
    docker_vols+=(-v "${stripped_web_tpl}:/root/.local/share/godot/export_templates/4.4.1.stable/web_nothreads_release.zip:ro")
  else
    echo "==> Using full standard Godot 4.4.1 Web export template (set PLAYHOUSE_USE_STRIPPED_TEMPLATES=1 to re-enable stripped templates)"
  fi
  exec docker run --rm --init \
    "${docker_env[@]}" \
    "${docker_vols[@]}" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/build-web.sh "$@"
fi

stripped_web_tpl_in_container="/workspace/docker/godot-android/.stripped-templates/web_nothreads_release.zip"
target_web_tpl="/root/.local/share/godot/export_templates/4.4.1.stable/web_nothreads_release.zip"
if [[ "${PLAYHOUSE_USE_STRIPPED_TEMPLATES:-0}" == "1" && -f "${stripped_web_tpl_in_container}" ]] && ! cmp -s "${stripped_web_tpl_in_container}" "${target_web_tpl}" 2>/dev/null; then
  echo "==> Installing stripped Web export template into ${target_web_tpl}"
  cp -f "${stripped_web_tpl_in_container}" "${target_web_tpl}"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${SCRIPT_DIR}/gdext-guard.sh"

OUTPUT_DIR="/workspace/public/godot"
HTML_OUTPUT="${OUTPUT_DIR}/playhouse.html"

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}"/playhouse.*

runtime_cfg_file="${PROJECT_DIR}/assets/config/runtime_config.json"
runtime_cfg_backup=""
cleanup() {
  playhouse_restore_stream_gdext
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

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

playhouse_disable_stream_gdext "${PROJECT_DIR}"

echo "==> Importing Godot project (${PROJECT_DIR})..."
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import

echo "==> Exporting Web (single-threaded) release to ${HTML_OUTPUT}..."
timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --export-release "Web" "${HTML_OUTPUT}"

REQUIRED_FILES=(
  "playhouse.html"
  "playhouse.js"
  "playhouse.wasm"
  "playhouse.pck"
)

for artifact in "${REQUIRED_FILES[@]}"; do
  artifact_path="${OUTPUT_DIR}/${artifact}"
  if [[ ! -s "${artifact_path}" ]]; then
    echo "ERROR: Export completed but ${artifact_path} is missing or empty." >&2
    exit 1
  fi
done

chmod -R a+rX "${OUTPUT_DIR}"

echo "==> Built Web export successfully in ${OUTPUT_DIR}:"
for artifact in "${REQUIRED_FILES[@]}"; do
  artifact_path="${OUTPUT_DIR}/${artifact}"
  echo "    ${artifact}: $(wc -c < "${artifact_path}") bytes"
done
