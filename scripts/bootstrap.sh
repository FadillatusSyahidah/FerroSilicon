#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${PROJECT_ROOT}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "Missing .env file in ${PROJECT_ROOT}. Copy .env.example to .env and configure it before running bootstrap."
  exit 1
fi

set -a
source "${ENV_FILE}"
set +a

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:${PATH}"

ensure_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1"
    exit 1
  fi
}

ensure_command brew
ensure_command curl
ensure_command perl

# Derive runtime paths and secondary variables used by templates.
export STACK_LISTEN_ADDRESS="${STACK_LISTEN_ADDRESS:-127.0.0.1}"
export STACK_PROJECT_ROOT="${PROJECT_ROOT}"
export STACK_CONFIG_DIR="${STACK_HOME}/config"
export STACK_RUNTIME_DIR="${STACK_HOME}/runtime"
export STACK_RUN_DIR="${STACK_RUNTIME_DIR}/run"
export STACK_LOG_DIR="${STACK_RUNTIME_DIR}/logs"
export STACK_LOG_NGINX_DIR="${STACK_LOG_DIR}/nginx"
export STACK_LOG_PHP_DIR="${STACK_LOG_DIR}/php"
export STACK_LOG_MARIADB_DIR="${STACK_LOG_DIR}/mariadb"
export STACK_NGINX_ERROR_LOG="${STACK_LOG_DIR}/nginx/error.log"
export STACK_NGINX_ACCESS_LOG="${STACK_LOG_DIR}/nginx/access.log"
export STACK_PHP82_FPM_LOG="${STACK_LOG_DIR}/php/php82-fpm.log"
export STACK_PHP83_FPM_LOG="${STACK_LOG_DIR}/php/php83-fpm.log"
export STACK_PHP82_SLOW_LOG="${STACK_LOG_DIR}/php/php82-slow.log"
export STACK_PHP83_SLOW_LOG="${STACK_LOG_DIR}/php/php83-slow.log"
export STACK_PHP82_PHP_LOG="${STACK_LOG_DIR}/php/php82-php.log"
export STACK_PHP83_PHP_LOG="${STACK_LOG_DIR}/php/php83-php.log"
export STACK_DB_LOG_DIR="${STACK_LOG_DIR}/mariadb"
export STACK_DB_LOG_FILE="${STACK_LOG_DIR}/mariadb/mariadb.log"
export STACK_DB_SLOW_LOG="${STACK_LOG_DIR}/mariadb/slow.log"
export STACK_TLS_DIR="${STACK_RUNTIME_DIR}/certs"
export STACK_STATE_DIR="${STACK_RUNTIME_DIR}/state"
export STACK_WEBROOT="${STACK_RUNTIME_DIR}/webroot"
export STACK_WEBROOT_PUBLIC="${STACK_WEBROOT}/public"
export STACK_ADMINER_DIR="${STACK_WEBROOT}/adminer"
export STACK_VHOSTS_DIR="${STACK_WEBROOT}/sites"
export STACK_DB_DATA_DIR="${STACK_RUNTIME_DIR}/mariadb/data"
export STACK_DB_SOCKET="${STACK_RUN_DIR}/mariadb.sock"
export STACK_NGINX_PID="${STACK_RUN_DIR}/nginx.pid"
export STACK_PHP_SESSION_DIR="${STACK_RUNTIME_DIR}/php/sessions"
export STACK_PHP_WSDL_DIR="${STACK_RUNTIME_DIR}/php/wsdlcache"
export STACK_LAUNCHD_DOMAIN="${STACK_LAUNCHD_DOMAIN:-dev.ferrosilicon}"
export STACK_LAUNCHD_DIR="${STACK_HOME}/launchd"
export STACK_PHP_USER="${STACK_PHP_USER:-${USER}}"
export STACK_PHP_GROUP="${STACK_PHP_GROUP:-staff}"
export STACK_ADMINER_FILENAME="${STACK_ADMINER_FILENAME:-adminer.php}"
export STACK_ENABLE_ADMINER="${STACK_ENABLE_ADMINER:-0}"
export STACK_PHP_SUPPORTED="8.2 8.3"
export STACK_MKCERT_HOSTS="${STACK_MKCERT_HOSTS:-${STACK_DEFAULT_DOMAIN} localhost 127.0.0.1 ${STACK_LISTEN_ADDRESS}}"

ensure_formula() {
  local formula="$1"
  if ! brew list --formula "$formula" >/dev/null 2>&1; then
    echo "Installing Homebrew formula: $formula"
    brew install "$formula"
  else
    echo "Homebrew formula already installed: $formula"
  fi
}

render_template() {
  local src="$1"
  local dest="$2"
  mkdir -p "$(dirname "$dest")"
  perl -pe 's/\$\{([^}]+)\}/$ENV{$1}//ge' "$src" > "$dest"
}

render_tree() {
  local src_root="$1"
  local dest_root="$2"
  find "$src_root" -type d | while read -r dir; do
    local rel="${dir#"${src_root}"/}"
    mkdir -p "${dest_root}/${rel}"
  done
  find "$src_root" -type f | while read -r file; do
    local rel="${file#"${src_root}"/}"
    render_template "$file" "${dest_root}/${rel}"
  done
}

echo "Ensuring directory layout under ${STACK_HOME}"
mkdir -p \
  "${STACK_HOME}" \
  "${STACK_CONFIG_DIR}" \
  "${STACK_RUNTIME_DIR}" \
  "${STACK_RUN_DIR}" \
  "${STACK_LOG_NGINX_DIR}" \
  "${STACK_LOG_PHP_DIR}" \
  "${STACK_LOG_MARIADB_DIR}" \
  "${STACK_WEBROOT_PUBLIC}" \
  "${STACK_ADMINER_DIR}" \
  "${STACK_VHOSTS_DIR}" \
  "${STACK_TLS_DIR}" \
  "${STACK_STATE_DIR}" \
  "${STACK_DB_DATA_DIR}" \
  "${STACK_LAUNCHD_DIR}" \
  "${STACK_CONFIG_DIR}/nginx/sites-enabled" \
  "${STACK_PHP_SESSION_DIR}" \
  "${STACK_PHP_WSDL_DIR}"

cp "${ENV_FILE}" "${STACK_HOME}/.env"

echo "Ensuring Homebrew dependencies"
ensure_formula nginx
for version in ${STACK_PHP_SUPPORTED}; do
  ensure_formula "php@${version}"
done
ensure_formula mariadb
ensure_formula mkcert

echo "Rendering configuration templates"
render_tree "${PROJECT_ROOT}/config/nginx" "${STACK_CONFIG_DIR}/nginx"
render_tree "${PROJECT_ROOT}/config/php/8.2" "${STACK_CONFIG_DIR}/php/8.2"
render_tree "${PROJECT_ROOT}/config/php/8.3" "${STACK_CONFIG_DIR}/php/8.3"
render_tree "${PROJECT_ROOT}/config/mariadb" "${STACK_CONFIG_DIR}/mariadb"
render_tree "${PROJECT_ROOT}/config/launchd/user" "${STACK_LAUNCHD_DIR}"
render_tree "${PROJECT_ROOT}/config/mkcert" "${STACK_CONFIG_DIR}/mkcert"

DEFAULT_SITE="${STACK_CONFIG_DIR}/nginx/sites-available/${STACK_DEFAULT_DOMAIN}.conf"
if [[ ! -f "${DEFAULT_SITE}" ]]; then
  render_template "${PROJECT_ROOT}/config/nginx/sites-available/default.conf" "${DEFAULT_SITE}"
fi

if [[ ! -L "${STACK_CONFIG_DIR}/nginx/sites-enabled/${STACK_DEFAULT_DOMAIN}.conf" ]]; then
  ln -sf "../sites-available/${STACK_DEFAULT_DOMAIN}.conf" "${STACK_CONFIG_DIR}/nginx/sites-enabled/${STACK_DEFAULT_DOMAIN}.conf"
fi

echo "Synchronizing starter webroot"
rsync -a "${PROJECT_ROOT}/webroot/" "${STACK_WEBROOT}/"

DEFAULT_INDEX="${STACK_WEBROOT_PUBLIC}/index.php"
if [[ ! -f "${DEFAULT_INDEX}" ]]; then
  cat <<'PHP' > "${DEFAULT_INDEX}"
<?php
phpinfo();
PHP
fi

ADMINER_FILE="${STACK_ADMINER_DIR}/${STACK_ADMINER_FILENAME}"
if [[ "${STACK_ENABLE_ADMINER}" == "1" && ! -f "${ADMINER_FILE}" ]]; then
  echo "Fetching Adminer"
  curl -fsSL "https://www.adminer.org/latest.php" -o "${ADMINER_FILE}"
fi

echo "Configuring TLS certificates"
SANITIZED_HOSTS=()
for entry in ${STACK_MKCERT_HOSTS}; do
  [[ -n "${entry}" ]] && SANITIZED_HOSTS+=("${entry}")
done
export STACK_ENABLED_MKCERT_HOSTS="${SANITIZED_HOSTS[*]}"

bash "${PROJECT_ROOT}/scripts/mkcert-setup.sh"

echo "Initializing MariaDB data directory"
if [[ ! -d "${STACK_DB_DATA_DIR}/mysql" ]]; then
  /opt/homebrew/opt/mariadb/bin/mysql_install_db --datadir="${STACK_DB_DATA_DIR}" --auth-root-authentication-method=socket
fi

echo "Installing launchd agents"
mkdir -p "${HOME}/Library/LaunchAgents"
for plist in "${STACK_LAUNCHD_DIR}/"*.plist; do
  base="$(basename "$plist")"
  ln -sf "${plist}" "${HOME}/Library/LaunchAgents/${base}"
done

bootout_if_loaded() {
  local label="$1"
  if launchctl print "gui/${UID}/${label}" >/dev/null 2>&1; then
    launchctl bootout "gui/${UID}/${label}" || true
  fi
}

bootstrap_agent() {
  local label="$1"
  local plist_path="$2"
  bootout_if_loaded "$label"
  launchctl bootstrap "gui/${UID}" "$plist_path"
  launchctl enable "gui/${UID}/${label}"
  launchctl kickstart -k "gui/${UID}/${label}"
}

php_symlink_socket() {
  local version="$1"
  local short="${version/./}"
  ln -sf "${STACK_RUN_DIR}/php${short}-fpm.sock" "${STACK_RUN_DIR}/php-fpm.sock"
}

echo "Bootstrapping services"
NGINX_LABEL="${STACK_LAUNCHD_DOMAIN}.nginx"
bootstrap_agent "${NGINX_LABEL}" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.nginx.plist"

MARIADB_LABEL="${STACK_LAUNCHD_DOMAIN}.mariadb"
bootstrap_agent "${MARIADB_LABEL}" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.mariadb.plist"

for version in ${STACK_PHP_SUPPORTED}; do
  short="${version/./}"
  label="${STACK_LAUNCHD_DOMAIN}.php${short}"
  plist="${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.php${short}.plist"
  if [[ "${version}" == "${STACK_PHP_VERSION}" ]]; then
    bootstrap_agent "${label}" "${plist}"
    php_symlink_socket "${version}"
    echo "${version}" > "${STACK_STATE_DIR}/active_php_version"
  else
    bootout_if_loaded "${label}"
  fi
done

echo "Bootstrap complete. Use scripts/ferroctl for lifecycle management."
