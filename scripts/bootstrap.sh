#!/usr/bin/env bash

set -euo pipefail
trap 'echo -e "[31m[BOOTSTRAP ERROR][0m line $LINENO"; exit 1' ERR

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

ensure_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    log_error "Required command '$1' is not available."
    exit 1
  fi
}

ensure_command perl
ensure_command rsync
ensure_command mkcert
ensure_command launchctl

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

if ! command -v envsubst >/dev/null 2>&1 && [[ -x "/opt/homebrew/opt/gettext/bin/envsubst" ]]; then
  export PATH="/opt/homebrew/opt/gettext/bin:${PATH}"
fi
ensure_command envsubst
ensure_command rg

log_info "Creating directory structure under ${STACK_HOME}"
mkdir -p   "${STACK_ETC_DIR}/nginx"   "${STACK_SITES_AVAILABLE_DIR}"   "${STACK_SITES_ENABLED_DIR}"   "${STACK_ETC_DIR}/php/8.3/php-fpm.d"   "${STACK_ETC_DIR}/php/8.2/php-fpm.d"   "${STACK_ETC_DIR}/mariadb"   "${STACK_ETC_DIR}/mkcert"   "${STACK_TLS_DIR}"   "${STACK_LAUNCHD_DIR}"   "${STACK_VAR_DIR}/www"   "${STACK_WEBROOT_PUBLIC}"   "${STACK_ADMINER_DIR}"   "${STACK_VHOSTS_DIR}"   "${STACK_LOG_NGINX_DIR}"   "${STACK_LOG_PHPFPM_DIR}/8.2"   "${STACK_LOG_PHPFPM_DIR}/8.3"   "${STACK_LOG_MARIADB_DIR}"   "${STACK_RUN_DIR}"   "${STACK_DB_DATA_DIR}"   "${STACK_STATE_DIR}"   "${STACK_HOME}/bin"

substitute() {
  local src="$1"
  local dest="$2"
  mkdir -p "$(dirname "${dest}")"
  envsubst < "${src}" > "${dest}"
}

log_info "Deploying configuration files"
substitute "${PROJECT_ROOT}/config/nginx/nginx.conf" "${STACK_ETC_DIR}/nginx/nginx.conf"
substitute "${PROJECT_ROOT}/config/nginx/fastcgi_params" "${STACK_ETC_DIR}/nginx/fastcgi_params"
cp "${PROJECT_ROOT}/config/nginx/mime.types" "${STACK_ETC_DIR}/nginx/mime.types"
substitute "${PROJECT_ROOT}/config/nginx/sites-available/default.conf" "${STACK_SITES_AVAILABLE_DIR}/default.conf"
cp "${PROJECT_ROOT}/config/nginx/sites-available/template.conf" "${STACK_SITES_AVAILABLE_DIR}/template.conf"

substitute "${PROJECT_ROOT}/config/php/8.3/php.ini" "${STACK_ETC_DIR}/php/8.3/php.ini"
substitute "${PROJECT_ROOT}/config/php/8.3/php-fpm.d/www.conf" "${STACK_ETC_DIR}/php/8.3/php-fpm.d/www.conf"
substitute "${PROJECT_ROOT}/config/php/8.2/php.ini" "${STACK_ETC_DIR}/php/8.2/php.ini"
substitute "${PROJECT_ROOT}/config/php/8.2/php-fpm.d/www.conf" "${STACK_ETC_DIR}/php/8.2/php-fpm.d/www.conf"

substitute "${PROJECT_ROOT}/config/mariadb/my.cnf" "${STACK_ETC_DIR}/mariadb/my.cnf"
substitute "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.nginx.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.nginx.plist"
substitute "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.php82.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.php82.plist"
substitute "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.php83.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.php83.plist"
substitute "${PROJECT_ROOT}/config/launchd/user/dev.ferrosilicon.mariadb.plist" "${STACK_LAUNCHD_DIR}/${STACK_LAUNCHD_DOMAIN}.mariadb.plist"

if rg '\${STACK_' "${STACK_ETC_DIR}" >/dev/null; then
  log_error "Detected unsubstituted STACK placeholders in ${STACK_ETC_DIR}."
  exit 1
fi

log_info "Linking default site"
ln -sf "../sites-available/default.conf" "${STACK_SITES_ENABLED_DIR}/default.conf"

log_info "Synchronising webroot"
rsync -a "${PROJECT_ROOT}/webroot/" "${STACK_WEBROOT}/"

INDEX_FILE="${STACK_WEBROOT_PUBLIC}/index.php"
cat > "${INDEX_FILE}" <<'PHP'
<?php
$dsn = sprintf('mysql:host=127.0.0.1;port=%s;dbname=', getenv('STACK_DB_PORT') ?: '3306');
$pdoStatus = 'not attempted';
try {
    $pdo = new PDO($dsn, 'dev', 'dev', [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $pdoStatus = 'successful (dev/dev user)';
} catch (PDOException $e) {
    $pdoStatus = 'failed: ' . $e->getMessage();
}
?>
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <title>FerroSilicon</title>
    <style>
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; background: #0f172a; color: #f8fafc; margin: 0; }
        main { max-width: 720px; margin: 80px auto; padding: 24px; background: rgba(15, 23, 42, 0.8); border-radius: 16px; }
        h1 { font-size: 2.4rem; margin-bottom: 0.5rem; }
        section { margin-top: 1.5rem; }
        code { background: rgba(30, 41, 59, 0.9); padding: 0.25rem 0.5rem; border-radius: 6px; }
        pre { white-space: pre-wrap; word-break: break-word; background: rgba(30, 41, 59, 0.9); padding: 12px; border-radius: 8px; }
    </style>
</head>
<body>
<main>
    <h1>FerroSilicon Stack Ready</h1>
    <p>PHP info and connectivity check below.</p>

    <section>
        <h2>PDO Connectivity</h2>
        <p>Attempt to connect using <code>dev/dev</code> user: <strong><?= htmlspecialchars($pdoStatus, ENT_QUOTES) ?></strong></p>
        <p>Create the user with: <code>CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';</code></p>
    </section>

    <section>
        <h2>phpinfo()</h2>
        <?php phpinfo(); ?>
    </section>
</main>
</body>
</html>
PHP

chmod 644 "${INDEX_FILE}"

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
  if launchctl print "gui/${UID}/${label}" >/dev/null 2>&1; then
    launchctl bootout "gui/${UID}/${label}" || true
  fi
  launchctl bootstrap "gui/${UID}" "${plist_path}"
  launchctl enable "gui/${UID}/${label}"
}

log_info "Loading launch agents (php → mariadb → nginx)"
launch_agent "${STACK_LAUNCHD_DOMAIN}.php${STACK_PHP_VERSION_NO_DOT}" "${USER_PLIST_DIR}/${STACK_LAUNCHD_DOMAIN}.php${STACK_PHP_VERSION_NO_DOT}.plist"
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
