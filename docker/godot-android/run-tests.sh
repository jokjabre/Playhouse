#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1; then
  docker_env=()
  if [[ -n "${GODOT_TIMEOUT_SEC:-}" ]]; then
    docker_env+=(-e "GODOT_TIMEOUT_SEC=${GODOT_TIMEOUT_SEC}")
  fi
  exec docker run --rm --init \
    "${docker_env[@]}" \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/run-tests.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${SCRIPT_DIR}/gdext-guard.sh"
trap playhouse_restore_stream_gdext EXIT

GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-120}"

playhouse_disable_stream_gdext "${PROJECT_DIR}"

echo "==> Importing Godot project (${PROJECT_DIR})..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --import

echo "==> Running headless GDScript tests..."
timeout --kill-after=10 "${GODOT_TIMEOUT_SEC}" \
  godot --headless --path "${PROJECT_DIR}" --script res://tests/run_tests.gd
