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

INDEX_FILE="${STACK_WEBROOT_PUBLIC}/index.php"
cat > "${INDEX_FILE}" <<'PHP'
<?php
declare(strict_types=1);

header('Content-Type: text/html; charset=utf-8');

$phpVersion = PHP_VERSION;
$sapi = php_sapi_name();
$loadedIni = php_ini_loaded_file();
$additionalIni = php_ini_scanned_files();

$opcacheStatus = [
    'enabled' => false,
    'jit' => false,
    'memory' => null,
];

if (function_exists('opcache_get_status')) {
    $status = opcache_get_status(false);
    if ($status !== false) {
        $opcacheStatus['enabled'] = !empty($status['opcache_enabled']);
        $opcacheStatus['jit'] = !empty($status['jit']['enabled'] ?? false);
        $opcacheStatus['memory'] = isset($status['memory_usage']['used_memory'], $status['memory_usage']['free_memory'], $status['memory_usage']['buffer_size'])
            ? [
                'used' => $status['memory_usage']['used_memory'],
                'free' => $status['memory_usage']['free_memory'],
                'buffer' => $status['memory_usage']['buffer_size'],
            ]
            : null;
    }
}

$stackDbPort = getenv('STACK_DB_PORT') ?: '3306';
$dsn = sprintf('mysql:host=127.0.0.1;port=%s;dbname=', $stackDbPort);
$pdoStatus = [
    'ok' => false,
    'message' => 'Connection not attempted.',
];

try {
    $pdo = new PDO($dsn, 'dev', 'dev', [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_TIMEOUT => 3,
    ]);
    $pdoStatus['ok'] = true;
    $pdoStatus['message'] = 'Connected using PDO with credentials dev/dev.';
} catch (Throwable $e) {
    $pdoStatus['message'] = 'Connection failed: ' . $e->getMessage();
}

$formatBytes = static function (?int $bytes): ?string {
    if ($bytes === null) {
        return null;
    }
    $units = ['B', 'KB', 'MB', 'GB'];
    $precision = 2;
    $value = $bytes;
    $unitIndex = 0;
    while ($value >= 1024 && $unitIndex < count($units) - 1) {
        $value /= 1024;
        $unitIndex++;
    }
    return round($value, $precision) . ' ' . $units[$unitIndex];
};
?>
<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <title>FerroSilicon</title>
    <style>
        :root {
            color-scheme: dark;
        }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
            background: radial-gradient(circle at top, #223 0%, #0b1324 55%, #050913 100%);
            color: #f8fafc;
            margin: 0;
        }
        main {
            max-width: 960px;
            margin: 72px auto;
            padding: 32px;
            background: rgba(15, 23, 42, 0.85);
            border-radius: 24px;
            box-shadow: 0 32px 80px rgba(15, 23, 42, 0.65);
        }
        h1 {
            font-size: 2.8rem;
            margin-bottom: 0.75rem;
        }
        section {
            margin-top: 32px;
        }
        h2 {
            font-size: 1.6rem;
            margin-bottom: 0.75rem;
        }
        table {
            width: 100%;
            border-collapse: collapse;
            background: rgba(12, 20, 35, 0.6);
            border-radius: 12px;
            overflow: hidden;
        }
        th, td {
            padding: 14px 18px;
            border-bottom: 1px solid rgba(148, 163, 184, 0.2);
        }
        th {
            text-align: left;
            font-weight: 600;
            color: #e2e8f0;
        }
        td {
            color: #cbd5f5;
        }
        tr:last-child td {
            border-bottom: none;
        }
        .tag {
            display: inline-flex;
            align-items: center;
            gap: 6px;
            padding: 4px 12px;
            border-radius: 999px;
            background: rgba(59, 130, 246, 0.16);
            color: #bfdbfe;
            font-size: 0.85rem;
        }
        .tag.ok {
            background: rgba(16, 185, 129, 0.16);
            color: #bbf7d0;
        }
        .tag.err {
            background: rgba(248, 113, 113, 0.24);
            color: #fecaca;
        }
        code {
            background: rgba(30, 41, 59, 0.9);
            padding: 2px 6px;
            border-radius: 6px;
            font-family: ui-monospace, SFMono-Regular, SFMono, Menlo, Consolas, monospace;
        }
        .instructions {
            display: grid;
            gap: 12px;
            margin-top: 16px;
        }
        .instructions pre {
            background: rgba(15, 23, 42, 0.85);
            border-radius: 14px;
            padding: 16px;
            overflow-x: auto;
        }
        footer {
            margin-top: 40px;
            font-size: 0.9rem;
            color: rgba(226, 232, 240, 0.75);
        }
    </style>
</head>
<body>
<main>
    <header>
        <h1>FerroSilicon Stack Ready</h1>
        <p>Local Apple Silicon runtime orchestrated by launchd, Homebrew, and mkcert.</p>
        <p>Serving from <code><?= htmlspecialchars(getcwd(), ENT_QUOTES) ?></code></p>
    </header>

    <section>
        <h2>PHP Overview</h2>
        <table>
            <tr>
                <th>Version</th>
                <td><?= htmlspecialchars($phpVersion, ENT_QUOTES) ?></td>
            </tr>
            <tr>
                <th>SAPI</th>
                <td><?= htmlspecialchars($sapi, ENT_QUOTES) ?></td>
            </tr>
            <tr>
                <th>Loaded php.ini</th>
                <td><?= $loadedIni ? htmlspecialchars($loadedIni, ENT_QUOTES) : '<em>Not found</em>' ?></td>
            </tr>
            <tr>
                <th>Additional .ini files</th>
                <td><?= $additionalIni ? htmlspecialchars($additionalIni, ENT_QUOTES) : '<em>None detected</em>' ?></td>
            </tr>
        </table>
    </section>

    <section>
        <h2>OPcache</h2>
        <table>
            <tr>
                <th>Status</th>
                <td>
                    <span class="tag <?= $opcacheStatus['enabled'] ? 'ok' : 'err' ?>">
                        <?= $opcacheStatus['enabled'] ? 'Enabled' : 'Disabled' ?>
                    </span>
                </td>
            </tr>
            <tr>
                <th>JIT</th>
                <td><?= $opcacheStatus['jit'] ? 'Enabled' : 'Disabled' ?></td>
            </tr>
            <tr>
                <th>Memory</th>
                <td>
                    <?php if ($opcacheStatus['memory']): ?>
                        Used <?= $formatBytes($opcacheStatus['memory']['used']) ?>
                        • Free <?= $formatBytes($opcacheStatus['memory']['free']) ?>
                        • Buffer <?= $formatBytes($opcacheStatus['memory']['buffer']) ?>
                    <?php else: ?>
                        <em>Not available</em>
                    <?php endif; ?>
                </td>
            </tr>
        </table>
    </section>

    <section>
        <h2>PDO Connectivity (MariaDB)</h2>
        <table>
            <tr>
                <th>DSN</th>
                <td><code><?= htmlspecialchars($dsn, ENT_QUOTES) ?></code></td>
            </tr>
            <tr>
                <th>Status</th>
                <td>
                    <span class="tag <?= $pdoStatus['ok'] ? 'ok' : 'err' ?>">
                        <?= $pdoStatus['ok'] ? 'Connected' : 'Not Connected' ?>
                    </span>
                    <?= htmlspecialchars($pdoStatus['message'], ENT_QUOTES) ?>
                </td>
            </tr>
        </table>
        <div class="instructions">
            <p><strong>Create the development account if missing:</strong></p>
            <pre><code>CREATE USER 'dev'@'localhost' IDENTIFIED BY 'dev';
GRANT ALL PRIVILEGES ON *.* TO 'dev'@'localhost' WITH GRANT OPTION;</code></pre>
            <p>For security, avoid using the default root account without a password and never expose MariaDB beyond <code>127.0.0.1</code>.</p>
        </div>
    </section>

    <section>
        <h2>Quick Diagnostics</h2>
        <table>
            <tr>
                <th>ferroctl</th>
                <td><code>./scripts/ferroctl status</code></td>
            </tr>
            <tr>
                <th>SwiftUI Dashboard</th>
                <td>Open <code>App/FerroSilicon.xcodeproj</code> and run the <strong>FerroSilicon</strong> scheme.</td>
            </tr>
            <tr>
                <th>Logs</th>
                <td>Tail logs under <code>${STACK_HOME}/var/log</code> or use the SwiftUI app’s Logs tab.</td>
            </tr>
        </table>
    </section>

    <footer>
        PHP <?= htmlspecialchars($phpVersion, ENT_QUOTES) ?> • FerroSilicon stack served over Nginx, PHP-FPM, and MariaDB with mkcert TLS.
    </footer>
</main>
</body>
</html>
PHP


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
