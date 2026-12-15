#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
IMAGE_NAME="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"

if ! command -v godot >/dev/null 2>&1; then
  exec docker run --rm --init \
    -v "${REPO_ROOT}:/workspace" \
    "${IMAGE_NAME}" \
    /workspace/docker/godot-android/run-tests.sh "$@"
fi

PROJECT_DIR="/workspace/tv-godot"
if [[ ! -f "${PROJECT_DIR}/project.godot" ]]; then
  echo "ERROR: Godot project not found at ${PROJECT_DIR}/project.godot" >&2
  exit 1
fi

echo "==> Importing Godot project (${PROJECT_DIR})..."
godot --headless --path "${PROJECT_DIR}" --import

echo "==> Running headless GDScript tests..."
godot --headless --path "${PROJECT_DIR}" --script res://tests/run_tests.gd
