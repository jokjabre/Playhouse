#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if [[ $# -eq 0 ]]; then
  echo "Usage:" >&2
  echo "  $0 --import-only" >&2
  echo "  $0 <chassis-id-1> [chassis-id-2 ...]" >&2
  exit 1
fi

IMPORT_ONLY="0"
if [[ "${1}" == "--import-only" ]]; then
  IMPORT_ONLY="1"
  shift
fi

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
  if [[ -n "${PLAYHOUSE_PREVIEW_DIR:-}" ]]; then
    docker_env+=(-e "PLAYHOUSE_PREVIEW_DIR=${PLAYHOUSE_PREVIEW_DIR}")
  fi
  args=()
  if [[ "${IMPORT_ONLY}" == "1" ]]; then
    args+=(--import-only)
  else
    args+=("$@")
  fi
  exec docker run --rm --init \
    "${docker_env[@]}" \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/.agents/skills/import-car-glb/scripts/import-and-preview.sh "${args[@]}"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${REPO_ROOT}/docker/godot-android/gdext-guard.sh"
trap playhouse_restore_stream_gdext EXIT

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-120}"
RENDER_DRIVER="${PREVIEW_RENDER_DRIVER:-vulkan}"

playhouse_disable_stream_gdext "${PROJECT_DIR}"

echo "==> Importing Godot project (${PROJECT_DIR})..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import

if [[ "${IMPORT_ONLY}" == "1" ]]; then
  echo "==> Import complete (--import-only)."
  exit 0
fi

if [[ $# -eq 0 ]]; then
  echo "ERROR: No chassis IDs provided." >&2
  exit 1
fi

if [[ -z "${VK_ICD_FILENAMES:-}" ]]; then
  if [[ -f /usr/share/vulkan/icd.d/lvp_icd.x86_64.json ]]; then
    export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json
  elif [[ -f /usr/share/vulkan/icd.d/lvp_icd.json ]]; then
    export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
  fi
fi

CHASSIS_CSV="$(IFS=,; echo "$*")"
PREVIEWS_DIR="${PLAYHOUSE_PREVIEW_DIR:-/workspace/.temp/car-preview}"
mkdir -p "${PREVIEWS_DIR}"

export PLAYHOUSE_PREVIEW_CHASSIS="${CHASSIS_CSV}"
export PLAYHOUSE_PREVIEW_DIR="${PREVIEWS_DIR}"

PREVIEW_SCRIPT="/workspace/.agents/skills/import-car-glb/scripts/preview_car_glb.gd"
echo "==> Rendering preview for [${CHASSIS_CSV}] (driver=${RENDER_DRIVER})..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --audio-driver Dummy --path "${PROJECT_DIR}" --rendering-driver "${RENDER_DRIVER}" --quit-after 60 --script "${PREVIEW_SCRIPT}"

png_count="$(find "${PREVIEWS_DIR}" -maxdepth 1 -type f -name '*.png' -size +0c | wc -l | tr -d ' ')"
if [[ "${png_count}" -eq 0 ]]; then
  echo "ERROR: No preview PNGs generated in ${PREVIEWS_DIR}." >&2
  exit 1
fi
echo "==> Generated ${png_count} preview PNG(s) in ${PREVIEWS_DIR}:"
find "${PREVIEWS_DIR}" -maxdepth 1 -type f -name '*.png' -size +0c | sort
