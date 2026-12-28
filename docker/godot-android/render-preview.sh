#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1 || ! command -v xvfb-run >/dev/null 2>&1; then
  docker_env=()
  if [[ -n "${PREVIEW_RENDER_DRIVER:-}" ]]; then
    docker_env+=(-e "PREVIEW_RENDER_DRIVER=${PREVIEW_RENDER_DRIVER}")
  fi
  if [[ -n "${VK_ICD_FILENAMES:-}" ]]; then
    docker_env+=(-e "VK_ICD_FILENAMES=${VK_ICD_FILENAMES}")
  fi
  if [[ -n "${GODOT_TIMEOUT_SEC:-}" ]]; then
    docker_env+=(-e "GODOT_TIMEOUT_SEC=${GODOT_TIMEOUT_SEC}")
  fi
  exec docker run --rm --init \
    "${docker_env[@]}" \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/render-preview.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${SCRIPT_DIR}/gdext-guard.sh"
trap playhouse_restore_stream_gdext EXIT

SCRIPT_PATH="${1:-res://tests/capture_previews.gd}"
RENDER_DRIVER="${PREVIEW_RENDER_DRIVER:-vulkan}"
case "${RENDER_DRIVER}" in
  vulkan|opengl3) ;;
  *)
    echo "ERROR: Unsupported PREVIEW_RENDER_DRIVER='${RENDER_DRIVER}'. Expected 'vulkan' or 'opengl3'." >&2
    exit 1
    ;;
esac

if [[ -z "${VK_ICD_FILENAMES:-}" ]]; then
  if [[ -f /usr/share/vulkan/icd.d/lvp_icd.x86_64.json ]]; then
    export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
  elif [[ -f /usr/share/vulkan/icd.d/lvp_icd.json ]]; then
    export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
  fi
fi

PREVIEWS_DIR="/workspace/.temp/previews"
export PLAYHOUSE_PREVIEW_DIR="${PREVIEWS_DIR}"
mkdir -p "${PREVIEWS_DIR}"

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-180}"

playhouse_disable_stream_gdext "${PROJECT_DIR}"

echo "==> Importing Godot project (${PROJECT_DIR})..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import

echo "==> Rendering preview via ${SCRIPT_PATH} (driver=${RENDER_DRIVER})..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --audio-driver Dummy --path "${PROJECT_DIR}" --rendering-driver "${RENDER_DRIVER}" --script "${SCRIPT_PATH}"

if [[ "${SCRIPT_PATH}" == *"capture_previews.gd"* ]]; then
  png_count="$(find "${PREVIEWS_DIR}" -maxdepth 3 -type f -name '*.png' -size +0c | wc -l | tr -d ' ')"
  if [[ "${png_count}" -eq 0 ]]; then
    echo "ERROR: Expected at least one non-empty .png file in ${PREVIEWS_DIR}." >&2
    exit 1
  fi
  echo "==> Verified ${png_count} non-empty preview PNG(s) in ${PREVIEWS_DIR}."
fi
