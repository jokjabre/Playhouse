#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE_NAME="${PLAYHOUSE_TEMPLATE_BUILDER_IMAGE:-playhouse-godot-template-builder:4.4.1}"
OUT_DIR="${SCRIPT_DIR}/.stripped-templates"

TARGET="all"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      TARGET="${2:?Missing value for --target}"
      shift 2
      ;;
    *)
      echo "Usage: $0 [--target web|android|all]" >&2
      exit 1
      ;;
  esac
done

mkdir -p "${OUT_DIR}"

echo "==> Building template builder Docker image (${IMAGE_NAME})..."
docker build -t "${IMAGE_NAME}" "${SCRIPT_DIR}/stripped-templates"

echo "==> Compiling stripped Godot 4.4.1-stable templates (target=${TARGET})..."
docker run --rm --init \
  -v "${OUT_DIR}:/out" \
  "${IMAGE_NAME}" \
  --target "${TARGET}" --out /out

echo "==> Stripped template artifacts:"
ls -lh "${OUT_DIR}"
