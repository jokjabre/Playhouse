#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_DIR="${REPO_ROOT}/tv-godot"

# shellcheck source=docker/godot-android/gdext-guard.sh
source "${REPO_ROOT}/docker/godot-android/gdext-guard.sh"

GODOT_VERSION="4.4.1"
GODOT_BIN_DIR="${GIS_GODOT_BIN_DIR:-/tmp/godot-bin}"
GODOT_BIN="${GODOT_BIN_DIR}/godot"
export XDG_DATA_HOME="${GIS_GODOT_XDG_DATA_HOME:-/tmp/godot-xdg}"
TEMPLATES_DIR="${XDG_DATA_HOME}/godot/export_templates/${GODOT_VERSION}.stable"
GODOT_TIMEOUT_SEC="${GODOT_TIMEOUT_SEC:-300}"

ensure_godot_binary() {
  if [[ -x "${GODOT_BIN}" ]]; then
    return 0
  fi

  local tmp_dir
  tmp_dir="$(mktemp -d /tmp/gis-godot-bin.XXXXXX)"
  trap "rm -rf '${tmp_dir}'" EXIT

  echo "==> Downloading Godot ${GODOT_VERSION}-stable Linux binary to ${GODOT_BIN}..."
  mkdir -p "${GODOT_BIN_DIR}"
  curl -fsSL \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" \
    -o "${tmp_dir}/godot.zip"
  unzip -q "${tmp_dir}/godot.zip" -d "${tmp_dir}/extract"
  mv "${tmp_dir}/extract/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "${GODOT_BIN}"
  chmod +x "${GODOT_BIN}"
  rm -rf "${tmp_dir}"
  trap - EXIT
}

ensure_web_templates() {
  if [[ -f "${TEMPLATES_DIR}/web_nothreads_release.zip" && -f "${TEMPLATES_DIR}/version.txt" ]]; then
    return 0
  fi

  local tmp_dir
  tmp_dir="$(mktemp -d /tmp/gis-godot-tpl.XXXXXX)"
  trap "rm -rf '${tmp_dir}'" EXIT

  echo "==> Downloading Godot ${GODOT_VERSION}-stable Web export templates to ${TEMPLATES_DIR}..."
  mkdir -p "${TEMPLATES_DIR}"
  curl -fsSL \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" \
    -o "${tmp_dir}/templates.tpz"
  unzip -q "${tmp_dir}/templates.tpz" "templates/web_nothreads_*" "templates/version.txt" -d "${tmp_dir}/extract"
  mv "${tmp_dir}/extract/templates/"* "${TEMPLATES_DIR}/"

  if [[ ! -f "${TEMPLATES_DIR}/web_nothreads_release.zip" || ! -f "${TEMPLATES_DIR}/version.txt" ]]; then
    echo "ERROR: Web export templates missing after extraction in ${TEMPLATES_DIR}" >&2
    exit 1
  fi
  rm -rf "${tmp_dir}"
  trap - EXIT
}

cmd_setup() {
  ensure_godot_binary
  ensure_web_templates
  "${GODOT_BIN}" --version
}

cmd_test() {
  ensure_godot_binary
  trap playhouse_restore_stream_gdext EXIT
  playhouse_disable_stream_gdext "${PROJECT_DIR}"
  echo "==> Importing Godot project (${PROJECT_DIR})..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --import
  echo "==> Running tv-godot headless test suite..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --script res://tests/run_tests.gd
}

cmd_lab() {
  ensure_godot_binary
  trap playhouse_restore_stream_gdext EXIT
  playhouse_disable_stream_gdext "${PROJECT_DIR}"
  echo "==> Importing Godot project (${PROJECT_DIR})..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --import
  echo "==> Running Scenario Lab headless runner..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --quit --path "${PROJECT_DIR}" --script res://tests/run_lab.gd -- "$@"
}

cmd_build_web() {
  ensure_godot_binary
  ensure_web_templates

  local output_dir="${REPO_ROOT}/public/godot"
  mkdir -p "${output_dir}"
  local stage_dir
  stage_dir="$(mktemp -d "${output_dir}/.staging.XXXXXX")"
  local html_output="${stage_dir}/playhouse.html"

  trap '[[ -n "${stage_dir:-}" ]] && rm -rf "${stage_dir}"; playhouse_restore_stream_gdext' EXIT
  playhouse_disable_stream_gdext "${PROJECT_DIR}"

  echo "==> Importing Godot project (${PROJECT_DIR})..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --import

  echo "==> Exporting Web (single-threaded) release to ${html_output}..."
  timeout --kill-after=15 "${GODOT_TIMEOUT_SEC}" \
    "${GODOT_BIN}" --headless --path "${PROJECT_DIR}" --export-release "Web" "${html_output}"

  local required_files=("playhouse.html" "playhouse.js" "playhouse.wasm" "playhouse.pck")
  for artifact in "${required_files[@]}"; do
    local artifact_path="${stage_dir}/${artifact}"
    if [[ ! -s "${artifact_path}" ]]; then
      echo "ERROR: Export completed but ${artifact_path} is missing or empty." >&2
      exit 1
    fi
  done

  # Swap staged artifacts into public/godot atomically per file so a running dev server
  # never serves 404/500 while Godot is still exporting.
  local exported_file
  for exported_file in "${stage_dir}"/playhouse.*; do
    mv -f "${exported_file}" "${output_dir}/$(basename "${exported_file}")"
  done
  rm -rf "${stage_dir}"

  echo "==> Built Web export successfully in ${output_dir}:"
  for artifact in "${required_files[@]}"; do
    local artifact_path="${output_dir}/${artifact}"
    echo "    ${artifact}: $(wc -c < "${artifact_path}") bytes"
  done
}

case "${1:-}" in
  setup)
    cmd_setup
    ;;
  test)
    cmd_test
    ;;
  lab)
    shift
    cmd_lab "$@"
    ;;
  build-web)
    cmd_build_web
    ;;
  *)
    echo "Usage: ./scripts/gis-godot.sh <setup|test|lab|build-web>" >&2
    exit 1
    ;;
esac
