#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/.env"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "Missing .env file. Copy .env.example to .env and customize before running bootstrap."
  exit 1
fi

set -a
source "${ENV_FILE}"
set +a

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:${PATH}"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing required command: $1"
    exit 1
  fi
}

require_command brew
require_command curl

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

echo "Creating directory layout under ${FERRO_BASE_DIR}"
mkdir -p \
  "${FERRO_BASE_DIR}" \
  "${FERRO_CONFIG_DIR}" \
  "${FERRO_LOG_DIR}/nginx" \
  "${FERRO_LOG_DIR}/php" \
  "${FERRO_LOG_DIR}/mariadb" \
  "${FERRO_WEBROOT}/public" \
  "${FERRO_VHOSTS_DIR}" \
  "${FERRO_BASE_DIR}/php/sessions" \
  "${FERRO_BASE_DIR}/php/wsdlcache" \
  "${FERRO_RUN_DIR}" \
  "${FERRO_DB_DATA_DIR}" \
  "${FERRO_TLS_CERT_DIR}" \
  "${FERRO_STATE_DIR}" \
  "${FERRO_BASE_DIR}/launchd"

cp "${ENV_FILE}" "${FERRO_BASE_DIR}/.env"

echo "Ensuring dependencies"
ensure_formula nginx
ensure_formula "php@8.2"
ensure_formula "php@8.3"
ensure_formula mariadb
ensure_formula mkcert

echo "Rendering configuration"
render_tree "${SCRIPT_DIR}/config/nginx" "${FERRO_CONFIG_DIR}/nginx"
render_tree "${SCRIPT_DIR}/config/php/8.2" "${FERRO_CONFIG_DIR}/php/8.2"
render_tree "${SCRIPT_DIR}/config/php/8.3" "${FERRO_CONFIG_DIR}/php/8.3"
render_tree "${SCRIPT_DIR}/config/mariadb" "${FERRO_CONFIG_DIR}/mariadb"
render_tree "${SCRIPT_DIR}/config/mkcert" "${FERRO_CONFIG_DIR}/mkcert"

DEFAULT_INDEX="${FERRO_WEBROOT}/public/index.php"
if [[ ! -f "${DEFAULT_INDEX}" ]]; then
  cat <<'PHP' > "${DEFAULT_INDEX}"
<?php
phpinfo();
PHP
fi

ADMINER_PATH="${FERRO_WEBROOT}/public/${FERRO_ADMINER_FILENAME}"
if [[ ! -f "${ADMINER_PATH}" ]]; then
  echo "Downloading Adminer to ${ADMINER_PATH}"
  curl -fsSL "https://www.adminer.org/latest.php" -o "${ADMINER_PATH}"
fi

MKCERT_HOSTS_FILE="${FERRO_CONFIG_DIR}/mkcert/hosts.txt"
if [[ -f "${MKCERT_HOSTS_FILE}" ]]; then
  mapfile -t MKCERT_HOSTS < <(grep -v '^\s*$' "${MKCERT_HOSTS_FILE}")
else
  MKCERT_HOSTS=("${FERRO_SERVER_NAME}" "localhost" "127.0.0.1")
fi

echo "Configuring TLS certificates via mkcert"
mkcert -install
CERT_FILE="${FERRO_TLS_CERT_DIR}/${FERRO_SERVER_NAME}.pem"
KEY_FILE="${FERRO_TLS_CERT_DIR}/${FERRO_SERVER_NAME}-key.pem"
mkcert -cert-file "${CERT_FILE}" -key-file "${KEY_FILE}" "${MKCERT_HOSTS[@]}"

echo "Initializing MariaDB data directory"
if [[ ! -d "${FERRO_DB_DATA_DIR}/mysql" ]]; then
  /opt/homebrew/opt/mariadb/bin/mysql_install_db --datadir="${FERRO_DB_DATA_DIR}" --auth-root-authentication-method=socket
fi

echo "Rendering launchd plists"
for plist in "${SCRIPT_DIR}/launchd/"*.plist; do
  base="$(basename "$plist")"
  render_template "$plist" "${FERRO_BASE_DIR}/launchd/${base}"
  ln -sf "${FERRO_BASE_DIR}/launchd/${base}" "${HOME}/Library/LaunchAgents/${base}"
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
  ln -sf "${FERRO_RUN_DIR}/php${version/./}-fpm.sock" "${FERRO_RUN_DIR}/php-fpm.sock"
}

echo "Bootstrapping services"
NGINX_LABEL="${FERRO_LAUNCHD_DOMAIN}.nginx"
bootstrap_agent "${NGINX_LABEL}" "${FERRO_BASE_DIR}/launchd/com.ferrosilicon.nginx.plist"

MARIADB_LABEL="${FERRO_LAUNCHD_DOMAIN}.mariadb"
bootstrap_agent "${MARIADB_LABEL}" "${FERRO_BASE_DIR}/launchd/com.ferrosilicon.mariadb.plist"

for version in ${FERRO_AVAILABLE_PHP}; do
  label="${FERRO_LAUNCHD_DOMAIN}.php${version/./}"
  plist_path="${FERRO_BASE_DIR}/launchd/com.ferrosilicon.php${version/./}.plist"
  if [[ "${version}" == "${FERRO_DEFAULT_PHP}" ]]; then
    bootstrap_agent "$label" "$plist_path"
    php_symlink_socket "$version"
    echo "${version}" > "${FERRO_STATE_DIR}/active_php_version"
  else
    bootout_if_loaded "$label"
  fi
done

echo "Bootstrap complete. Use ./scripts/ferroctl to manage services."
