#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_FILE="${REPO_ROOT}/.temp/logs/verify.log"

MODE="default"
HOST_OVERRIDE="auto" # auto | on | off
INCLUDE_RECEIVER=false
FAIL_FAST=false

usage() {
  cat <<'EOF'
Usage: ./scripts/verify.sh [options]

Runs selected Playhouse tests, parity checks, and builds silently.
Prints exactly ONE summary line to stdout and overwrites .temp/logs/verify.log
with a top-level summary, failure highlights, and full step logs.

Options:
  --quick, --tests  Run pwa-lint, pwa-test, parity, godot-tests (no builds)
  --pwa             Run pwa-lint, pwa-test, pwa-build, parity
  --godot           Run godot-tests, web-export (add --host for linux-host)
  --host            Include linux-host build (C++ GDExtension + ctest + export)
  --no-host         Skip linux-host build
  --receiver        Include receiver-apk build
  --all             Include all steps (incl. linux-host & receiver-apk)
  --fail-fast       Stop immediately after the first failed step
  --log <path>      Override log file path (default: .temp/logs/verify.log)
  -h, --help        Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --quick|--tests)
      MODE="quick"
      shift
      ;;
    --pwa)
      MODE="pwa"
      shift
      ;;
    --godot)
      MODE="godot"
      shift
      ;;
    --host)
      HOST_OVERRIDE="on"
      shift
      ;;
    --no-host)
      HOST_OVERRIDE="off"
      shift
      ;;
    --receiver)
      INCLUDE_RECEIVER=true
      shift
      ;;
    --all)
      MODE="all"
      HOST_OVERRIDE="on"
      INCLUDE_RECEIVER=true
      shift
      ;;
    --fail-fast)
      FAIL_FAST=true
      shift
      ;;
    --log)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "verify: ERROR (--log requires a path)" >&2
        exit 2
      fi
      LOG_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "verify: ERROR (unknown option: $1)" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Detect host environment & Docker daemon state via scripts/detect-env.sh
HOST_ENV="local"
DOCKER_STATE="missing"
PIPELINE="gis-godot"
HAS_DOCKER=false
if [[ -x "${SCRIPT_DIR}/detect-env.sh" ]]; then
  eval "$("${SCRIPT_DIR}/detect-env.sh")"
  HOST_ENV="${PLAYHOUSE_ENV:-local}"
  DOCKER_STATE="${PLAYHOUSE_DOCKER:-missing}"
  PIPELINE="${PLAYHOUSE_GODOT_PIPELINE:-gis-godot}"
elif command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  DOCKER_STATE="running"
  PIPELINE="docker"
fi
if [[ "${DOCKER_STATE}" == "running" ]]; then
  HAS_DOCKER=true
fi

HAS_PC_HOST_IMAGE=false
if "${HAS_DOCKER}" && docker image inspect "${PLAYHOUSE_HOST_IMAGE:-playhouse-pc-host}" >/dev/null 2>&1; then
  HAS_PC_HOST_IMAGE=true
fi

# Build step list
STEPS=()
case "${MODE}" in
  quick)
    STEPS=(pwa-lint pwa-test parity godot-tests)
    ;;
  pwa)
    STEPS=(pwa-lint pwa-test pwa-build parity)
    ;;
  godot)
    STEPS=(godot-tests web-export)
    ;;
  default|all)
    STEPS=(pwa-lint pwa-test pwa-build parity godot-tests web-export)
    ;;
esac

if [[ "${HOST_OVERRIDE}" == "on" ]]; then
  STEPS+=(linux-host)
elif [[ "${HOST_OVERRIDE}" == "auto" && "${MODE}" == "default" && "${HAS_PC_HOST_IMAGE}" == "true" ]]; then
  STEPS+=(linux-host)
fi

if "${INCLUDE_RECEIVER}"; then
  STEPS+=(receiver-apk)
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/playhouse-verify-XXXXXX")"
START_EPOCH="$(date +%s)"
INTERRUPTED=false

STEP_NAMES=()
STEP_STATUSES=()
STEP_DURATIONS=()
STEP_CODES=()
STEP_NOTES=()
STEP_LOGS=()

display_log_path() {
  if [[ "${LOG_FILE}" == "${REPO_ROOT}/"* ]]; then
    echo "${LOG_FILE#"${REPO_ROOT}/"}"
  else
    echo "${LOG_FILE}"
  fi
}

write_report() {
  local overall="$1"
  local total_elapsed="$2"
  local now_iso
  now_iso="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  local branch="unknown"
  local head_sha="unknown"
  if command -v git >/dev/null 2>&1 && git -C "${REPO_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    branch="$(git -C "${REPO_ROOT}" rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
    head_sha="$(git -C "${REPO_ROOT}" rev-parse --short HEAD 2>/dev/null || echo unknown)"
  fi

  mkdir -p "$(dirname "${LOG_FILE}")"
  local tmp_report="${TMP_DIR}/report.log"
  local i

  {
    echo "================================================================"
    echo "PLAYHOUSE VERIFY REPORT — ${overall}"
    echo "================================================================"
    echo "Timestamp : ${now_iso}"
    echo "Branch    : ${branch} (${head_sha})"
    echo "Mode      : ${MODE}"
    echo "Host Env  : ${HOST_ENV}"
    echo "Docker    : ${DOCKER_STATE}"
    echo "Pipeline  : ${PIPELINE}"
    echo "Duration  : ${total_elapsed}s"
    if "${INTERRUPTED}"; then
      echo "Note      : Run was interrupted before all steps completed."
    fi
    echo ""
    printf "%-14s  %-6s  %6s  %4s  %s\n" "STEP" "STATUS" "TIME" "EXIT" "DETAIL"
    printf "%-14s  %-6s  %6s  %4s  %s\n" "--------------" "------" "------" "----" "------"
    for i in "${!STEP_NAMES[@]}"; do
      printf "%-14s  %-6s  %5ss  %4s  %s\n" \
        "${STEP_NAMES[$i]}" \
        "${STEP_STATUSES[$i]}" \
        "${STEP_DURATIONS[$i]}" \
        "${STEP_CODES[$i]}" \
        "${STEP_NOTES[$i]}"
    done

    local any_failed=false
    for i in "${!STEP_NAMES[@]}"; do
      if [[ "${STEP_STATUSES[$i]}" == "FAIL" ]]; then
        any_failed=true
        break
      fi
    done

    if "${any_failed}"; then
      echo ""
      echo "================================================================"
      echo "FAILURE HIGHLIGHTS"
      echo "================================================================"
      for i in "${!STEP_NAMES[@]}"; do
        if [[ "${STEP_STATUSES[$i]}" != "FAIL" ]]; then
          continue
        fi
        local sname="${STEP_NAMES[$i]}"
        local slog="${STEP_LOGS[$i]}"
        echo ""
        echo "--- ${sname} (exit ${STEP_CODES[$i]}${STEP_NOTES[$i]:+, ${STEP_NOTES[$i]}}) ---"
        if [[ -s "${slog}" ]]; then
          local matches=""
          matches="$(grep -nE '(error TS[0-9]+|SCRIPT ERROR|Parse Error|ERROR:|not ok|FAILED|FAIL:|FAIL |Build failed|Command failed)' "${slog}" | head -n 40 || true)"
          if [[ -n "${matches}" ]]; then
            echo "[Matched error lines]"
            echo "${matches}"
            echo ""
          fi
          echo "[Last 60 lines]"
          tail -n 60 "${slog}"
        else
          echo "(no output captured)"
        fi
      done
    fi

    echo ""
    echo "================================================================"
    echo "FULL STEP LOGS"
    echo "================================================================"
    for i in "${!STEP_NAMES[@]}"; do
      local sname="${STEP_NAMES[$i]}"
      local slog="${STEP_LOGS[$i]}"
      echo ""
      echo ">>> [${sname}] status=${STEP_STATUSES[$i]} time=${STEP_DURATIONS[$i]}s exit=${STEP_CODES[$i]} <<<"
      if [[ -s "${slog}" ]]; then
        cat "${slog}"
      else
        echo "(no output)"
      fi
    done
  } > "${tmp_report}"

  mv -f "${tmp_report}" "${LOG_FILE}"
}

cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

on_interrupt() {
  INTERRUPTED=true
  local elapsed=$(( $(date +%s) - START_EPOCH ))
  write_report "FAIL (INTERRUPTED)" "${elapsed}"
  echo "verify: FAIL (interrupted after ${elapsed}s) — see $(display_log_path)"
  exit 130
}
trap on_interrupt INT TERM

run_step_cmd() {
  local step="$1"
  local log_path="$2"
  cd "${REPO_ROOT}" || return 1
  case "${step}" in
    pwa-lint)
      npm run lint > "${log_path}" 2>&1
      ;;
    pwa-test)
      npm test > "${log_path}" 2>&1
      ;;
    pwa-build)
      npm run build > "${log_path}" 2>&1
      ;;
    parity)
      node scripts/check-parity.mjs > "${log_path}" 2>&1
      ;;
    godot-tests)
      if "${HAS_DOCKER}"; then
        ./docker/godot-android/run-tests.sh > "${log_path}" 2>&1
      else
        ./scripts/gis-godot.sh test > "${log_path}" 2>&1
      fi
      ;;
    web-export)
      if "${HAS_DOCKER}"; then
        ./docker/godot-android/build-web.sh > "${log_path}" 2>&1
      else
        ./scripts/gis-godot.sh build-web > "${log_path}" 2>&1
      fi
      ;;
    linux-host)
      if ! "${HAS_DOCKER}"; then
        echo "Docker unavailable; cannot run build-linux-host.sh" > "${log_path}"
        return 1
      fi
      ./docker/godot-android/build-linux-host.sh > "${log_path}" 2>&1
      ;;
    receiver-apk)
      if ! "${HAS_DOCKER}"; then
        echo "Docker unavailable; cannot run build-receiver-apk.sh" > "${log_path}"
        return 1
      fi
      ./docker/godot-android/build-receiver-apk.sh > "${log_path}" 2>&1
      ;;
    *)
      echo "Unknown step: ${step}" > "${log_path}"
      return 1
      ;;
  esac
}

PASSED_COUNT=0
FAILED_COUNT=0
FAILED_NAMES=()

for step in "${STEPS[@]}"; do
  step_log="${TMP_DIR}/${step}.log"
  touch "${step_log}"
  t0="$(date +%s)"
  run_step_cmd "${step}" "${step_log}"
  rc=$?
  dt=$(( $(date +%s) - t0 ))

  status="PASS"
  note=""
  if [[ "${rc}" -ne 0 ]]; then
    status="FAIL"
    note="exit ${rc}"
  elif [[ "${step}" == "godot-tests" ]] && grep -qE '(SCRIPT ERROR|Parse Error)' "${step_log}"; then
    status="FAIL"
    note="Godot script/parse error"
    rc=1
  fi

  STEP_NAMES+=("${step}")
  STEP_STATUSES+=("${status}")
  STEP_DURATIONS+=("${dt}")
  STEP_CODES+=("${rc}")
  STEP_NOTES+=("${note}")
  STEP_LOGS+=("${step_log}")

  if [[ "${status}" == "PASS" ]]; then
    PASSED_COUNT=$((PASSED_COUNT + 1))
  else
    FAILED_COUNT=$((FAILED_COUNT + 1))
    FAILED_NAMES+=("${step}")
    if "${FAIL_FAST}"; then
      break
    fi
  fi
done

TOTAL_ELAPSED=$(( $(date +%s) - START_EPOCH ))
TOTAL_RUN=$((PASSED_COUNT + FAILED_COUNT))
REL_LOG="$(display_log_path)"

if [[ "${FAILED_COUNT}" -eq 0 ]]; then
  write_report "PASS" "${TOTAL_ELAPSED}"
  echo "verify: PASS (${PASSED_COUNT}/${TOTAL_RUN} passed in ${TOTAL_ELAPSED}s) — log: ${REL_LOG}"
  exit 0
fi

write_report "FAIL" "${TOTAL_ELAPSED}"
FAILED_LIST="$(IFS=,; echo "${FAILED_NAMES[*]}")"
echo "verify: FAIL (${FAILED_COUNT}/${TOTAL_RUN} failed: ${FAILED_LIST}) — see ${REL_LOG}"
exit 1
