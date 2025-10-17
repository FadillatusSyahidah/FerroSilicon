#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${PROJECT_ROOT}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "Unable to locate ${ENV_FILE}. Run this script from the FerroSilicon project root."
  exit 1
fi

set -a
source "${ENV_FILE}"
set +a

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:${PATH}"

# Derived values to keep output consistent with other tooling.
export STACK_LISTEN_ADDRESS="${STACK_LISTEN_ADDRESS:-127.0.0.1}"
export STACK_PROJECT_ROOT="${PROJECT_ROOT}"
export STACK_CONFIG_DIR="${STACK_HOME}/config"
export STACK_RUNTIME_DIR="${STACK_HOME}/runtime"
export STACK_RUN_DIR="${STACK_RUNTIME_DIR}/run"
export STACK_LOG_DIR="${STACK_RUNTIME_DIR}/logs"
export STACK_LOG_NGINX_DIR="${STACK_LOG_DIR}/nginx"
export STACK_LOG_PHP_DIR="${STACK_LOG_DIR}/php"
export STACK_LOG_MARIADB_DIR="${STACK_LOG_DIR}/mariadb"
export STACK_TLS_DIR="${STACK_RUNTIME_DIR}/certs"
export STACK_STATE_DIR="${STACK_RUNTIME_DIR}/state"
export STACK_WEBROOT="${STACK_RUNTIME_DIR}/webroot"
export STACK_DB_DATA_DIR="${STACK_RUNTIME_DIR}/mariadb/data"
export STACK_DB_SOCKET="${STACK_RUN_DIR}/mariadb.sock"
export STACK_LAUNCHD_DOMAIN="${STACK_LAUNCHD_DOMAIN:-dev.ferrosilicon}"
export STACK_LAUNCHD_DIR="${STACK_HOME}/launchd"
export STACK_PHP_SUPPORTED="8.2 8.3"
export STACK_NGINX_ERROR_LOG="${STACK_LOG_DIR}/nginx/error.log"
export STACK_NGINX_ACCESS_LOG="${STACK_LOG_DIR}/nginx/access.log"
export STACK_PHP82_PHP_LOG="${STACK_LOG_DIR}/php/php82-php.log"
export STACK_PHP83_PHP_LOG="${STACK_LOG_DIR}/php/php83-php.log"
export STACK_DB_LOG_FILE="${STACK_LOG_DIR}/mariadb/mariadb.log"

print_header() {
  printf '\n=== %s ===\n' "$1"
}

print_header "Environment"
echo "Stack home        : ${STACK_HOME}"
echo "Runtime root      : ${STACK_RUNTIME_DIR}"
echo "Config root       : ${STACK_CONFIG_DIR}"
echo "Default domain    : ${STACK_DEFAULT_DOMAIN}"
echo "Active PHP (env)  : ${STACK_PHP_VERSION}"
echo "HTTP/HTTPS ports  : ${STACK_HTTP_PORT} / ${STACK_HTTPS_PORT}"
echo "MariaDB port      : ${STACK_DB_PORT}"

print_header "Homebrew packages"
if brew list nginx php@8.2 php@8.3 mariadb mkcert >/dev/null 2>&1; then
  brew list --versions nginx php@8.2 php@8.3 mariadb mkcert
else
  echo "One or more required packages are not installed."
fi

print_header "Launchd status"
for service in nginx mariadb php82 php83; do
  label="${STACK_LAUNCHD_DOMAIN}.${service}"
  if launchctl print "gui/${UID}/${label}" >/dev/null 2>&1; then
    echo "${label}: loaded"
  else
    echo "${label}: not loaded"
  fi
done

print_header "Nginx config test"
if command -v /opt/homebrew/bin/nginx >/dev/null 2>&1; then
  if /opt/homebrew/bin/nginx -t -c "${STACK_CONFIG_DIR}/nginx/nginx.conf" >/tmp/ferrosilicon-nginx-test.log 2>&1; then
    echo "OK"
  else
    echo "FAILED"
    cat /tmp/ferrosilicon-nginx-test.log
  fi
else
  echo "Nginx binary not found at /opt/homebrew/bin/nginx"
fi

print_header "Recent logs"
for log in "${STACK_NGINX_ERROR_LOG}" "${STACK_PHP82_PHP_LOG}" "${STACK_PHP83_PHP_LOG}" "${STACK_DB_LOG_FILE}"; do
  if [[ -f "${log}" ]]; then
    echo "-- ${log}"
    tail -n 20 "${log}"
  fi
done

print_header "ferroctl status"
"${PROJECT_ROOT}/scripts/ferroctl" status || true
