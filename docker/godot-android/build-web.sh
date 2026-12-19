#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1; then
  docker_env=()
  docker_vols=(-v "${REPO_ROOT}:/workspace")
  if [[ -n "${GODOT_TIMEOUT_SEC:-}" ]]; then
    docker_env+=(-e "GODOT_TIMEOUT_SEC=${GODOT_TIMEOUT_SEC}")
  fi
  if [[ -n "${PLAYHOUSE_USE_STRIPPED_TEMPLATES:-}" ]]; then
    docker_env+=(-e "PLAYHOUSE_USE_STRIPPED_TEMPLATES=${PLAYHOUSE_USE_STRIPPED_TEMPLATES}")
  fi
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

OUTPUT_DIR="/workspace/public/godot"
HTML_OUTPUT="${OUTPUT_DIR}/playhouse.html"

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}"/playhouse.*

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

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
