#!/usr/bin/env bash

set -euo pipefail
trap 'echo "[BOOTSTRAP ERROR] line $LINENO"; exit 1' ERR

GREEN="[32m"
YELLOW="[33m"
RED="[31m"
RESET="[0m"

log_info() { echo -e "${YELLOW}[INFO]${RESET} $*"; }
log_success() { echo -e "${GREEN}[OK]${RESET} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
log_error() { echo -e "${RED}[ERROR]${RESET} $*" >&2; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${PROJECT_ROOT}/.env"

[[ -f "${ENV_FILE}" ]] || { log_error "Missing .env file at ${ENV_FILE}"; exit 1; }

if [[ "$(uname -m)" != "arm64" ]]; then
  log_error "FerroSilicon bootstrap requires an Apple Silicon (arm64) machine."
  exit 1
fi

BREW="/opt/homebrew/bin/brew"
if [[ ! -x "${BREW}" ]]; then
  log_error "Homebrew not found at ${BREW}. Install Homebrew for Apple Silicon first."
  exit 1
fi

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/opt/homebrew/opt/php@8.3/bin:/opt/homebrew/opt/php@8.3/sbin:/opt/homebrew/opt/php@8.2/bin:/opt/homebrew/opt/php@8.2/sbin:/opt/homebrew/opt/mariadb/bin:${PATH}"

ensure_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    log_error "Required command '$1' is not available."
    exit 1
  fi
}

ensure_command perl
ensure_command rsync
ensure_command launchctl
ensure_command curl

set -a
source "${ENV_FILE}"
set +a

: "${STACK_HOME:?STACK_HOME must be set in .env}"
: "${STACK_HTTP_PORT:?STACK_HTTP_PORT must be set in .env}"
: "${STACK_HTTPS_PORT:?STACK_HTTPS_PORT must be set in .env}"
: "${STACK_DB_PORT:?STACK_DB_PORT must be set in .env}"
: "${STACK_DEFAULT_DOMAIN:?STACK_DEFAULT_DOMAIN must be set in .env}"
: "${STACK_PHP_VERSION:?STACK_PHP_VERSION must be set in .env}"

export STACK_LAUNCHD_DOMAIN="${STACK_LAUNCHD_DOMAIN:-dev.ferrosilicon}"
export STACK_PHP_SUPPORTED="${STACK_PHP_SUPPORTED:-8.2 8.3}"
export STACK_ENABLE_ADMINER="${STACK_ENABLE_ADMINER:-0}"
export STACK_ADMINER_FILENAME="${STACK_ADMINER_FILENAME:-adminer.php}"
export STACK_PHP_PM_MAX_CHILDREN="${STACK_PHP_PM_MAX_CHILDREN:-20}"
export STACK_OPCACHE_MEM="${STACK_OPCACHE_MEM:-256}"
export STACK_MDB_BUFFER_POOL="${STACK_MDB_BUFFER_POOL:-512M}"

export STACK_ETC_DIR="${STACK_HOME}/etc"
export STACK_VAR_DIR="${STACK_HOME}/var"
export STACK_RUN_DIR="${STACK_VAR_DIR}/run"
export STACK_LOG_DIR="${STACK_VAR_DIR}/log"
export STACK_LOG_NGINX_DIR="${STACK_LOG_DIR}/nginx"
export STACK_LOG_PHPFPM_DIR="${STACK_LOG_DIR}/php-fpm"
export STACK_LOG_MARIADB_DIR="${STACK_LOG_DIR}/mariadb"
export STACK_TLS_DIR="${STACK_ETC_DIR}/ssl"
export STACK_WEBROOT="${STACK_VAR_DIR}/www"
export STACK_WEBROOT_PUBLIC="${STACK_WEBROOT}/public"
export STACK_ADMINER_DIR="${STACK_WEBROOT}/adminer"
export STACK_VHOSTS_DIR="${STACK_WEBROOT}/sites"
export STACK_STATE_DIR="${STACK_VAR_DIR}/state"
export STACK_DB_DATA_DIR="${STACK_VAR_DIR}/db"
export STACK_DB_SOCKET="${STACK_RUN_DIR}/mariadb.sock"
export STACK_LAUNCHD_DIR="${STACK_HOME}/launchd"
export STACK_SITES_AVAILABLE_DIR="${STACK_ETC_DIR}/nginx/sites-available"
export STACK_SITES_ENABLED_DIR="${STACK_ETC_DIR}/nginx/sites-enabled"
export STACK_PHP_VERSION_NO_DOT="${STACK_PHP_VERSION//./}"

PACKAGES=(nginx php@8.3 mariadb mkcert composer imagemagick php@8.2 ripgrep gettext)
for pkg in "${PACKAGES[@]}"; do
  if ! ${BREW} list --formula "$pkg" >/dev/null 2>&1; then
    log_info "Installing ${pkg} via Homebrew"
    ${BREW} install "$pkg"
  else
    log_info "${pkg} already installed"
  fi
done

ensure_command rg
ensure_command mkcert

render_template() {
  local src="$1"
  local dest="$2"
  mkdir -p "$(dirname "${dest}")"
  perl -0pe 's/\$\{([A-Za-z0-9_]+)\}/
    exists $ENV{$1} ? $ENV{$1} : die "Missing environment value for $1\n"
  /ge' "${src}" > "${dest}"
}

log_info "Creating directory structure under ${STACK_HOME}"
mkdir -p   "${STACK_ETC_DIR}/nginx"   "${STACK_SITES_AVAILABLE_DIR}"   "${STACK_SITES_ENABLED_DIR}"   "${STACK_ETC_DIR}/php/8.3/php-fpm.d"   "${STACK_ETC_DIR}/php/8.2/php-fpm.d"   "${STACK_ETC_DIR}/mariadb"   "${STACK_ETC_DIR}/mkcert"   "${STACK_TLS_DIR}"   "${STACK_LAUNCHD_DIR}"   "${STACK_VAR_DIR}/www"   "${STACK_WEBROOT_PUBLIC}"   "${STACK_ADMINER_DIR}"   "${STACK_VHOSTS_DIR}"   "${STACK_LOG_NGINX_DIR}"   "${STACK_LOG_PHPFPM_DIR}/8.2"   "${STACK_LOG_PHPFPM_DIR}/8.3"   "${STACK_LOG_MARIADB_DIR}"   "${STACK_RUN_DIR}"   "${STACK_DB_DATA_DIR}"   "${STACK_STATE_DIR}"   "${STACK_HOME}/bin"

log_info "Deploying configuration files"
render_template "${PROJECT_ROOT}/config/nginx/nginx.conf" "${STACK_ETC_DIR}/nginx/nginx.conf"
render_template "${PROJECT_ROOT}/config/nginx/fastcgi_params" "${STACK_ETC_DIR}/nginx/fastcgi_params"
cp "${PROJECT_ROOT}/config/nginx/mime.types" "${STACK_ETC_DIR}/nginx/mime.types"
render_template "${PROJECT_ROOT}/config/nginx/sites-available/default.conf" "${STACK_SITES_AVAILABLE_DIR}/default.conf"
cp "${PROJECT_ROOT}/config/nginx/sites-available/template.conf" "${STACK_SITES_AVAILABLE_DIR}/template.conf"

render_template "${PROJECT_ROOT}/config/php/8.3/php.ini" "${STACK_ETC_DIR}/php/8.3/php.ini"
render_template "${PROJECT_ROOT}/config/php/8.3/php-fpm.d/www.conf" "${STACK_ETC_DIR}/php/8.3/php-fpm.d/www.conf"
render_template "${PROJECT_ROOT}/config/php/8.2/php.ini" "${STACK_ETC_DIR}/php/8.2/php.ini"
render_template "${PROJECT_ROOT}/config/php/8.2/php-fpm.d/www.conf" "${STACK_ETC_DIR}/php/8.2/php-fpm.d/www.conf"

render_template "${PROJECT_ROOT}/config/mariadb/my.cnf" "${STACK_ETC_DIR}/mariadb/my.cnf"
render_template "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.nginx.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.nginx.plist"
render_template "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.php82.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.php82.plist"
render_template "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.php83.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.php83.plist"
render_template "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.mariadb.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.mariadb.plist"

if rg '\${STACK_' "${STACK_ETC_DIR}" "${STACK_LAUNCHD_DIR}" >/dev/null 2>&1; then
  log_error "Detected unsubstituted STACK placeholders in stack configuration."
  exit 1
fi

log_info "Linking default site"
ln -sf "../sites-available/default.conf" "${STACK_SITES_ENABLED_DIR}/default.conf"

log_info "Synchronising webroot"
rsync -a "${PROJECT_ROOT}/webroot/" "${STACK_WEBROOT}/"

INDEX_FILE="${STACK_WEBROOT_PUBLIC}/index.php"
cp "${PROJECT_ROOT}/webroot/public/index.php" "${INDEX_FILE}"

if [[ ! -d "${STACK_DB_DATA_DIR}/mysql" ]]; then
  log_info "Initializing MariaDB data directory"
  if command -v mariadb-install-db >/dev/null 2>&1; then
    mariadb-install-db \
      --defaults-file="${STACK_ETC_DIR}/mariadb/my.cnf" \
      --datadir="${STACK_DB_DATA_DIR}" \
      --basedir="/opt/homebrew/opt/mariadb" \
      >/dev/null
  elif command -v mysql_install_db >/dev/null 2>&1; then
    mysql_install_db \
      --defaults-file="${STACK_ETC_DIR}/mariadb/my.cnf" \
      --datadir="${STACK_DB_DATA_DIR}" \
      --basedir="/opt/homebrew/opt/mariadb" \
      >/dev/null
  else
    log_error "Neither mariadb-install-db nor mysql_install_db found in PATH."
  fi
fi

 
if [[ "${STACK_ENABLE_ADMINER}" == "1" ]]; then
  ADMINER_PATH="${STACK_ADMINER_DIR}/${STACK_ADMINER_FILENAME}"
  if [[ ! -f "${ADMINER_PATH}" ]]; then
    log_info "Downloading Adminer to ${ADMINER_PATH}"
    curl -fsSL "https://www.adminer.org/latest.php" -o "${ADMINER_PATH}"
    chmod 644 "${ADMINER_PATH}"
  fi
else
  log_info "Adminer not enabled (STACK_ENABLE_ADMINER=${STACK_ENABLE_ADMINER})."
fi

log_info "Provisioning TLS certificates via mkcert"
"${PROJECT_ROOT}/scripts/mkcert-setup.sh"

log_info "Copying launch agents to ~/Library/LaunchAgents"
USER_PLIST_DIR="${HOME}/Library/LaunchAgents"
mkdir -p "${USER_PLIST_DIR}"
for plist in "${STACK_LAUNCHD_DIR}"/*.plist; do
  cp "$plist" "${USER_PLIST_DIR}/$(basename "$plist")"
done

launch_agent() {
  local label="$1"
  local plist_path="$2"
  local target="gui/${UID}/${label}"
  if launchctl print "${target}" >/dev/null 2>&1; then
    launchctl bootout "${target}" || true
    local attempts=0
    while launchctl print "${target}" >/dev/null 2>&1; do
      if (( attempts >= 20 )); then
        echo -e "${YELLOW}[WARN]${RESET} ${label} still detaching from launchctl; continuing" >&2
        break
      fi
      sleep 0.25
      ((attempts++))
    done
  fi
  local bootstrap_status=1
  local bootstrap_attempts=0
  while (( bootstrap_status != 0 && bootstrap_attempts < 3 )); do
    if launchctl bootstrap "gui/${UID}" "${plist_path}"; then
      bootstrap_status=0
      break
    fi
    ((bootstrap_attempts++))
    sleep 0.5
  done
  if (( bootstrap_status != 0 )); then
    echo -e "${RED}[ERROR]${RESET} Failed to bootstrap ${label} from ${plist_path}" >&2
    exit 1
  fi
  launchctl enable "gui/${UID}/${label}"
}

log_info "Loading launch agents (php → mariadb → nginx)"
launch_agent "${STACK_LAUNCHD_DOMAIN}.php${STACK_PHP_VERSION_NO_DOT}" "${USER_PLIST_DIR}/${STACK_LAUNCHD_DOMAIN}.php${STACK_PHP_VERSION_NO_DOT}.plist"
ln -sf "${STACK_RUN_DIR}/php${STACK_PHP_VERSION_NO_DOT}-fpm.sock" "${STACK_RUN_DIR}/php-fpm.sock"
launch_agent "${STACK_LAUNCHD_DOMAIN}.mariadb" "${USER_PLIST_DIR}/${STACK_LAUNCHD_DOMAIN}.mariadb.plist"
launch_agent "${STACK_LAUNCHD_DOMAIN}.nginx" "${USER_PLIST_DIR}/${STACK_LAUNCHD_DOMAIN}.nginx.plist"

log_success "Bootstrap complete"
echo
echo -e "${GREEN}Endpoints${RESET}"
printf "  HTTP : http://%s:%s\n" "${STACK_DEFAULT_DOMAIN}" "${STACK_HTTP_PORT}"
printf "  HTTPS: https://%s:%s\n" "${STACK_DEFAULT_DOMAIN}" "${STACK_HTTPS_PORT}"
if [[ "${STACK_ENABLE_ADMINER}" == "1" ]]; then
  printf "  Adminer: https://%s:%s/adminer/%s\n" "${STACK_DEFAULT_DOMAIN}" "${STACK_HTTPS_PORT}" "${STACK_ADMINER_FILENAME}"
else
  printf "  Adminer: disabled (STACK_ENABLE_ADMINER=1 to enable)\n"
fi

echo
echo -e "${GREEN}Log directories${RESET}"
printf "  Nginx   : %s\n" "${STACK_LOG_NGINX_DIR}"
printf "  PHP-FPM : %s\n" "${STACK_LOG_PHPFPM_DIR}"
printf "  MariaDB : %s\n" "${STACK_LOG_MARIADB_DIR}"

echo
printf "Use %s to manage services.\n" "${PROJECT_ROOT}/scripts/ferroctl"
