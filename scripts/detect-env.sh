#!/usr/bin/env bash
# Concrete environment detector separating host environment (local | ci | cloud)
# from Docker daemon state (running | stopped | missing).
#
# Usage:
#   ./scripts/detect-env.sh                 # print KEY=value lines
#   ./scripts/detect-env.sh --json          # print JSON object
#   ./scripts/detect-env.sh --value <KEY>   # print a single value
set -euo pipefail

MODE="kv"
QUERY_KEY=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      MODE="json"
      shift
      ;;
    --value)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "detect-env: ERROR (--value requires a key name)" >&2
        exit 2
      fi
      MODE="value"
      QUERY_KEY="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,8p' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      echo "detect-env: ERROR (unknown option: $1)" >&2
      exit 2
      ;;
  esac
done

# 1. Distro family
detect_distro_family() {
  local uname_s
  uname_s="$(uname -s 2>/dev/null || echo unknown)"
  if [[ "${uname_s}" == "Darwin" ]]; then
    echo "darwin"
  elif [[ -f /var/lib/dpkg/status ]]; then
    echo "debian"
  elif [[ -f /etc/arch-release ]] || command -v pacman >/dev/null 2>&1; then
    echo "arch"
  else
    echo "other"
  fi
}

# 2. Docker daemon state (independent of host environment)
detect_docker_state() {
  if ! command -v docker >/dev/null 2>&1; then
    echo "missing"
  elif docker info >/dev/null 2>&1; then
    echo "running"
  else
    echo "stopped"
  fi
}

has_desktop_session() {
  [[ -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" || -n "${XDG_CURRENT_DESKTOP:-}" || -n "${DESKTOP_SESSION:-}" ]]
}

is_wsl() {
  [[ -n "${WSL_DISTRO_NAME:-}" || -n "${WSL_INTEROP:-}" ]] && return 0
  if [[ -r /proc/version ]] && grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null; then
    return 0
  fi
  return 1
}

is_in_container() {
  [[ -f /.dockerenv || -f /run/.containerenv ]] && return 0
  if [[ -r /proc/1/cgroup ]] && grep -qE '(docker|containerd|kubepods|lxc|gvisor|runsc)' /proc/1/cgroup 2>/dev/null; then
    return 0
  fi
  return 1
}

has_cloud_env_var() {
  [[ -n "${GOOGLE_CLOUD_SHELL:-}" ]] && return 0
  [[ -n "${CLOUD_SHELL:-}" ]] && return 0
  [[ -n "${CODESPACES:-}" ]] && return 0
  [[ -n "${GITPOD_WORKSPACE_ID:-}" ]] && return 0
  [[ -n "${IDX_CHANNEL:-}" ]] && return 0
  [[ -n "${MONOSPACE_ENV:-}" ]] && return 0
  [[ -n "${KUBERNETES_SERVICE_HOST:-}" ]] && return 0
  [[ -n "${COLAB_RELEASE_TAG:-}" ]] && return 0
  [[ -n "${GIS_SANDBOX:-}" ]] && return 0
  [[ -n "${AI_STUDIO_SANDBOX:-}" ]] && return 0
  return 1
}

# 3. Host environment: local | ci | cloud
detect_host_env() {
  local docker_state="$1"
  local distro="$2"

  # Honor explicit override
  case "${PLAYHOUSE_ENV:-}" in
    local|ci|cloud)
      echo "${PLAYHOUSE_ENV}"
      return 0
      ;;
  esac

  if has_cloud_env_var; then
    echo "cloud"
    return 0
  fi

  if ! has_desktop_session; then
    if [[ "${GITHUB_ACTIONS:-}" == "true" || "${GITLAB_CI:-}" == "true" || "${CI:-}" == "true" ]]; then
      echo "ci"
      return 0
    fi
    if is_in_container; then
      echo "cloud"
      return 0
    fi
    if [[ "${docker_state}" == "missing" && "${distro}" == "debian" ]] && ! is_wsl; then
      echo "cloud"
      return 0
    fi
  fi

  echo "local"
}

has_godot_bin() {
  command -v godot >/dev/null 2>&1 || [[ -x "${GIS_GODOT_BIN_DIR:-/tmp/godot-bin}/godot" ]]
}

# 4. Render backend for screenshots / race video
detect_render_backend() {
  local host_env="$1"
  local docker_state="$2"
  local image_name="${PLAYHOUSE_GODOT_IMAGE:-playhouse-godot-android}"
  local cloud_wrapper="${GIS_LOCALROOT:-/tmp/localroot}/xvfb-godot.sh"

  if [[ "${docker_state}" == "running" ]] && docker image inspect "${image_name}" >/dev/null 2>&1; then
    echo "docker"
  elif command -v xvfb-run >/dev/null 2>&1 && has_godot_bin; then
    echo "native-xvfb"
  elif [[ "${host_env}" == "local" ]] && [[ -n "${DISPLAY:-}" || -n "${WAYLAND_DISPLAY:-}" ]] && has_godot_bin; then
    echo "native-display"
  elif [[ -x "${cloud_wrapper}" ]]; then
    echo "cloud-xvfb"
  else
    echo "none"
  fi
}

PLAYHOUSE_DISTRO_FAMILY="$(detect_distro_family)"
PLAYHOUSE_DOCKER="$(detect_docker_state)"
PLAYHOUSE_ENV="$(detect_host_env "${PLAYHOUSE_DOCKER}" "${PLAYHOUSE_DISTRO_FAMILY}")"
if [[ "${PLAYHOUSE_DOCKER}" == "running" ]]; then
  PLAYHOUSE_GODOT_PIPELINE="docker"
else
  PLAYHOUSE_GODOT_PIPELINE="gis-godot"
fi
PLAYHOUSE_RENDER_BACKEND="$(detect_render_backend "${PLAYHOUSE_ENV}" "${PLAYHOUSE_DOCKER}")"

case "${MODE}" in
  kv)
    echo "PLAYHOUSE_ENV=${PLAYHOUSE_ENV}"
    echo "PLAYHOUSE_DOCKER=${PLAYHOUSE_DOCKER}"
    echo "PLAYHOUSE_GODOT_PIPELINE=${PLAYHOUSE_GODOT_PIPELINE}"
    echo "PLAYHOUSE_RENDER_BACKEND=${PLAYHOUSE_RENDER_BACKEND}"
    echo "PLAYHOUSE_DISTRO_FAMILY=${PLAYHOUSE_DISTRO_FAMILY}"
    ;;
  json)
    cat <<EOF
{
  "PLAYHOUSE_ENV": "${PLAYHOUSE_ENV}",
  "PLAYHOUSE_DOCKER": "${PLAYHOUSE_DOCKER}",
  "PLAYHOUSE_GODOT_PIPELINE": "${PLAYHOUSE_GODOT_PIPELINE}",
  "PLAYHOUSE_RENDER_BACKEND": "${PLAYHOUSE_RENDER_BACKEND}",
  "PLAYHOUSE_DISTRO_FAMILY": "${PLAYHOUSE_DISTRO_FAMILY}"
}
EOF
    ;;
  value)
    case "${QUERY_KEY}" in
      PLAYHOUSE_ENV) echo "${PLAYHOUSE_ENV}" ;;
      PLAYHOUSE_DOCKER) echo "${PLAYHOUSE_DOCKER}" ;;
      PLAYHOUSE_GODOT_PIPELINE) echo "${PLAYHOUSE_GODOT_PIPELINE}" ;;
      PLAYHOUSE_RENDER_BACKEND) echo "${PLAYHOUSE_RENDER_BACKEND}" ;;
      PLAYHOUSE_DISTRO_FAMILY) echo "${PLAYHOUSE_DISTRO_FAMILY}" ;;
      *)
        echo "detect-env: ERROR (unknown key: ${QUERY_KEY})" >&2
        exit 2
        ;;
    esac
    ;;
esac
