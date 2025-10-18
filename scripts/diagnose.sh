#!/usr/bin/env bash

set -euo pipefail
trap 'echo "[DIAG ERROR] line $LINENO"; exit 1' ERR

RED="\033[31m"
GREEN="\033[32m"
YELLOW="\033[33m"
RESET="\033[0m"

log_info() { echo -e "${YELLOW}[INFO]${RESET} $*"; }
log_success() { echo -e "${GREEN}[OK]${RESET} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
log_error() { echo -e "${RED}[ERROR]${RESET} $*" >&2; }

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/opt/homebrew/opt/php@8.3/bin:/opt/homebrew/opt/php@8.3/sbin:/opt/homebrew/opt/php@8.2/bin:/opt/homebrew/opt/php@8.2/sbin:/opt/homebrew/opt/mariadb/bin:${PATH}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${PROJECT_ROOT}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
  log_error "Unable to locate ${ENV_FILE}. Run this script from the FerroSilicon project root."
  exit 1
fi

set -a
source "${ENV_FILE}"
set +a

: "${STACK_HOME:?STACK_HOME must be defined}"
: "${STACK_HTTP_PORT:?STACK_HTTP_PORT must be defined}"
: "${STACK_HTTPS_PORT:?STACK_HTTPS_PORT must be defined}"
: "${STACK_DB_PORT:?STACK_DB_PORT must be defined}"
: "${STACK_PHP_VERSION:?STACK_PHP_VERSION must be defined}"

export STACK_ETC_DIR="${STACK_HOME}/etc"
export STACK_VAR_DIR="${STACK_HOME}/var"
export STACK_RUN_DIR="${STACK_VAR_DIR}/run"
export STACK_LOG_DIR="${STACK_VAR_DIR}/log"
export STACK_LOG_NGINX_DIR="${STACK_LOG_DIR}/nginx"
export STACK_LOG_PHPFPM_DIR="${STACK_LOG_DIR}/php-fpm"
export STACK_LOG_MARIADB_DIR="${STACK_LOG_DIR}/mariadb"
export STACK_DB_SOCKET="${STACK_RUN_DIR}/mariadb.sock"
export STACK_PHP_VERSION_NO_DOT="${STACK_PHP_VERSION//./}"
export STACK_TLS_DIR="${STACK_ETC_DIR}/ssl"
export STACK_LAUNCHD_DIR="${STACK_HOME}/launchd"
export STACK_DB_DATA_DIR="${STACK_VAR_DIR}/db"

if ! command -v envsubst >/dev/null 2>&1 && [[ -x "/opt/homebrew/opt/gettext/bin/envsubst" ]]; then
  export PATH="/opt/homebrew/opt/gettext/bin:${PATH}"
fi

failures=0

ensure_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    log_error "Missing required binary: $1"
    failures=1
  fi
}

check_port() {
  local name="$1"; shift
  local port="$1"
  if nc -z 127.0.0.1 "${port}" >/dev/null 2>&1; then
    log_success "${name} port ${port} reachable"
  else
    log_error "${name} port ${port} unreachable"
    failures=1
  fi
}

check_socket() {
  local path="$1"
  if [[ -S "${path}" ]]; then
    log_success "Socket present: ${path}"
  else
    log_error "Missing socket: ${path}"
    failures=1
  fi
}

check_directory() {
  local path="$1"
  if [[ -d "${path}" && -w "${path}" ]]; then
    log_success "Directory writable: ${path}"
  else
    log_error "Directory missing or not writable: ${path}"
    failures=1
  fi
}

check_placeholder_residue() {
  local paths=("${STACK_ETC_DIR}" "${STACK_VAR_DIR}" "${STACK_LAUNCHD_DIR}")
  local available=()
  for path in "${paths[@]}"; do
    [[ -d "${path}" ]] && available+=("${path}")
  done
  [[ ${#available[@]} -eq 0 ]] && return

  if command -v rg >/dev/null 2>&1; then
    if rg -n '\${STACK_' "${available[@]}" >/dev/null 2>&1; then
      log_error "Detected unsubstituted STACK placeholders in ${available[*]}"
      failures=1
    fi
  else
    if grep -R "\${STACK_" "${available[@]}" >/dev/null 2>&1; then
      log_error "Detected unsubstituted STACK placeholders in ${available[*]}"
      failures=1
    fi
  fi
}

log_info "Checking critical binaries"
for bin in nginx php php-fpm mkcert nc mariadb composer launchctl envsubst; do
  ensure_command "$bin"
done

log_info "Checking ports"
check_port HTTP "${STACK_HTTP_PORT}"
check_port HTTPS "${STACK_HTTPS_PORT}"
check_port MariaDB "${STACK_DB_PORT}"

log_info "Checking sockets"
check_socket "${STACK_RUN_DIR}/php${STACK_PHP_VERSION_NO_DOT}-fpm.sock"
check_socket "${STACK_RUN_DIR}/php-fpm.sock"
check_socket "${STACK_DB_SOCKET}"

log_info "Checking directory permissions"
check_directory "${STACK_VAR_DIR}"
check_directory "${STACK_ETC_DIR}"
check_directory "${STACK_LOG_NGINX_DIR}"
check_directory "${STACK_LOG_PHPFPM_DIR}"
check_directory "${STACK_LOG_MARIADB_DIR}"
check_directory "${STACK_RUN_DIR}"
check_directory "${STACK_DB_DATA_DIR}"

if [[ -f "${STACK_LOG_NGINX_DIR}/error.log" ]]; then
  log_info "Tail nginx/error.log"
  tail -n 50 "${STACK_LOG_NGINX_DIR}/error.log" || true
fi
if [[ -f "${STACK_LOG_PHPFPM_DIR}/php-fpm-${STACK_PHP_VERSION}.log" ]]; then
  log_info "Tail php-fpm log"
  tail -n 50 "${STACK_LOG_PHPFPM_DIR}/php-fpm-${STACK_PHP_VERSION}.log" || true
elif [[ -f "${STACK_LOG_PHPFPM_DIR}/php-fpm.log" ]]; then
  log_info "Tail php-fpm log"
  tail -n 50 "${STACK_LOG_PHPFPM_DIR}/php-fpm.log" || true
fi
if [[ -f "${STACK_LOG_MARIADB_DIR}/error.log" ]]; then
  log_info "Tail mariadb/error.log"
  tail -n 50 "${STACK_LOG_MARIADB_DIR}/error.log" || true
fi
if [[ -f "${STACK_LOG_NGINX_DIR}/access.log" ]]; then
  log_info "Tail nginx/access.log"
  tail -n 50 "${STACK_LOG_NGINX_DIR}/access.log" || true
fi

check_placeholder_residue

if [[ ${failures} -eq 0 ]]; then
  log_success "All diagnostics passed"
else
  log_error "Diagnostics finished with issues"
fi

exit "${failures}"
