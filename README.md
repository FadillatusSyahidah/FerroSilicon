# FerroSilicon

FerroSilicon is a macOS-native LEMP stack crafted specifically for Apple Silicon developers. It provisions Nginx, dual PHP-FPM pools (8.2 & 8.3), MariaDB, mkcert-backed TLS, and a SwiftUI control center that wraps launchd agents under a single `.env` contract.

## Overview

- **What it is:** a self-contained local development environment tailored to ARM64 Macs. It relies on Homebrew formulas and per-user `launchd` agents instead of virtual machines or containers.
- **Technology foundation:** classic LEMP components (Linux equivalent on macOS) orchestrated via bash scripts and templated configs rendered into `${STACK_HOME}`. mkcert handles TLS, and user-scoped LaunchAgents keep services isolated from system daemons.
- **Interfaces provided:**
  - `scripts/ferroctl` — a command-line orchestrator for automation and quick service control.
  - `App/FerroSilicon.xcodeproj` — a SwiftUI desktop app that exposes the same controls with dashboards, log tails, and a guided vhost wizard.
- **Primary use-case:** spin up repeatable PHP/MariaDB web projects with HTTPS locally, switch between PHP 8.2/8.3 on demand, and manage multiple virtual hosts without Docker or external dependencies.
- **Output artifacts:** rendered configs, TLS assets, logs, sockets, and databases are stored beneath `${STACK_HOME}` (default `${HOME}/.ferrosilicon`) keeping the git working tree clean.

## Features

- **Apple Silicon only**: tuned for arm64 macOS 14/15 with `/opt/homebrew`.
- **Launchd-managed services**: per-user agents for Nginx, MariaDB, and both PHP versions.
- **TLS everywhere**: automatic mkcert certificates under `${STACK_HOME}/etc/ssl`.
- **SwiftUI dashboard**: start/stop/restart services, tail logs, switch PHP, and create vhosts.
- **`ferroctl` CLI**: safe orchestration, PHP version switching, and vhost automation.
- **Composable configs**: templates in `config/` render into `${STACK_HOME}/etc`.
- **Diagnostics**: `scripts/diagnose.sh` inspects binaries, ports, sockets, logs, and placeholders.

## Architecture at a Glance

```
${STACK_HOME}
├── etc
│   ├── nginx (nginx.conf, fastcgi_params, sites-{available,enabled})
│   ├── php/{8.2,8.3}
│   ├── mariadb
│   ├── ssl (mkcert certificates)
│   └── launchd (user agents)
├── var
│   ├── www (webroot + vhosts)
│   ├── log/{nginx,php-fpm,mariadb}
│   ├── run (sockets, pid files)
│   └── db (MariaDB datadir)
└── state (active PHP marker and misc runtime files)
```

All scripts, templates, and the SwiftUI app source reside in the repository root. Runtime files never live inside the repo; they are generated beneath `${STACK_HOME}`.

## Prerequisites

- macOS 14 or 15 on Apple Silicon (arm64)
- Xcode Command Line Tools (`xcode-select --install`)
- Homebrew installed at `/opt/homebrew`
- mkcert/nss tools installed via Homebrew (handled during bootstrap if missing)

## Getting Started

```sh
git clone <repo>
cd FerroSilicon
cp .env.example .env
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

> The bootstrap script installs Homebrew formulas (nginx, php@8.2, php@8.3, mariadb, mkcert, composer, imagemagick), renders configs, provisions TLS via `scripts/mkcert-setup.sh`, syncs the bundled webroot, and boots launchd agents in the safe order PHP → MariaDB → Nginx.

Add the Homebrew PHP/MariaDB binary directories to your shell profile so helper scripts (diagnostics, CLI) can resolve `php-fpm` and `mariadb` without extra steps:

```sh
echo 'export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/opt/homebrew/opt/php@8.3/bin:/opt/homebrew/opt/php@8.3/sbin:/opt/homebrew/opt/php@8.2/bin:/opt/homebrew/opt/php@8.2/sbin:/opt/homebrew/opt/mariadb/bin:$PATH"' >> ~/.zshrc
```
Reload the shell (`source ~/.zshrc`) or restart Terminal afterwards.

## Access Points

- HTTP: <http://localhost:8080>
- HTTPS (mkcert): <https://localhost:8443>
- Adminer (optional): <https://localhost:8443/adminer/adminer.php> (requires `STACK_ENABLE_ADMINER=1`)
- SwiftUI Control App: open `App/FerroSilicon.xcodeproj` in Xcode (Apple Silicon target)

## `ferroctl` CLI Usage

All commands honour `.env`.

```sh
./scripts/ferroctl status
./scripts/ferroctl switch-php 8.2
./scripts/ferroctl vhost add mysite.local.dev ~/Sites/mysite/public
```

Additional helpers: `start|stop|restart [service]`, `vhost list`. Run with no arguments for usage.

### Service Lifecycle (CLI Quick Reference)

```sh
# Start the entire stack (PHP → MariaDB → Nginx)
./scripts/ferroctl start

# Stop everything safely (PHP → MariaDB → Nginx)
./scripts/ferroctl stop

# Reload/restart all services after config changes
./scripts/ferroctl restart

# Operate on a single service (nginx | mariadb | php | php@8.2 | php@8.3)
./scripts/ferroctl start nginx
./scripts/ferroctl stop php@8.2
```

### PHP Version Switching

```sh
# Switch the active PHP-FPM pool, update env + socket symlink, and reload nginx
./scripts/ferroctl switch-php 8.2
./scripts/ferroctl switch-php 8.3
```

### Virtual Host Automation

```sh
# Generate mkcert certificates (if missing), create nginx config, enable site, reload nginx
./scripts/ferroctl vhost add project.local.dev ~/Sites/project

# Inspect the available vhost templates
./scripts/ferroctl vhost list
```

## SwiftUI Dashboard

- Cards for PHP-FPM, MariaDB, Nginx (start/stop/restart).
- PHP version switcher (updates `.env`, sockets, launchd agents).
- Real-time log tail for Nginx, PHP-FPM, MariaDB with Finder integration.
- Vhost wizard (validates `<domain>.local.dev`, generates mkcert certs, reloads Nginx).
- Settings tab: displays resolved paths, ports, quick links (Adminer, webroot), and runs diagnostics.

### SwiftUI App Walkthrough

1. Open `App/FerroSilicon.xcodeproj` in Xcode (Apple Silicon target), run the **FerroSilicon** scheme.
2. **Dashboard** tab: monitor service status badges, start/stop/restart each component.
3. **Logs** tab: pick a log (nginx/php/mariadb), watch live tail, open the file in Finder.
4. **Vhost Wizard** tab: enter a `*.local.dev` hostname, optionally choose a docroot folder, then create the vhost (internally calls `ferroctl vhost add`).
5. **Settings** tab: switch PHP versions, open Adminer/webroot, run the diagnose script and review its output.

The GUI and CLI share the same `.env`, so changes made through either surface stay in sync.

## Troubleshooting

- **Port conflicts**: ensure 8080/8443/3306 are free; adjust in `.env` then rerun `./scripts/bootstrap.sh`.
- **Permission errors**: fix with `sudo chown -R "$USER":staff ${STACK_HOME}` and verify script execute bits.
- **TLS trust issues**: rerun `./scripts/mkcert-setup.sh` and restart browsers if mkcert changes root certs.
- **MariaDB reset**: stop services (`./scripts/ferroctl stop`), remove `${STACK_HOME}/var/db`, rerun bootstrap.
- **Privilege tables missing on MariaDB first boot**: initialise the datadir manually (only once) with `mariadb-install-db --defaults-file=${STACK_HOME}/etc/mariadb/my.cnf --datadir=${STACK_HOME}/var/db --basedir=/opt/homebrew/opt/mariadb` lalu jalankan `./scripts/ferroctl start`.
- **Launchd not loading**: run `launchctl list | grep dev.ferrosilicon` and check logs under `${STACK_HOME}/var/log`.

## Uninstall

```sh
launchctl bootout "gui/${UID}/dev.ferrosilicon.php82"
launchctl bootout "gui/${UID}/dev.ferrosilicon.php83"
launchctl bootout "gui/${UID}/dev.ferrosilicon.mariadb"
launchctl bootout "gui/${UID}/dev.ferrosilicon.nginx"
rm -rf "${STACK_HOME}"
```

Remove the copied LaunchAgents from `~/Library/LaunchAgents` if desired.

## Security Notes (Development Only)

- Services bind only to `127.0.0.1` by default; do not loosen this for public access.
- TLS private keys generated by mkcert are stored with `chmod 600` inside `${STACK_HOME}/etc/ssl`.
- Avoid enabling unnecessary PHP extensions; review `config/php/*/php.ini` before deploying elsewhere.
- Default MariaDB root password remains unset—create scoped users (e.g., dev/dev) and avoid external exposure.

## Acceptance Checklist

- `./scripts/bootstrap.sh` completes successfully on macOS ARM64.
- `launchctl list | grep dev.ferrosilicon` shows PHP-FPM, MariaDB, Nginx agents running.
- `http://localhost:8080` serves the FerroSilicon PHP info dashboard.
- `https://localhost:8443` presents a valid mkcert certificate.
- `./scripts/ferroctl switch-php 8.2` keeps the site responsive.
- SwiftUI app can start/stop/restart services, switch PHP, tail logs, and create `.local.dev` vhosts.
- Adminer opens when `STACK_ENABLE_ADMINER=1`.
- `./scripts/diagnose.sh` exits 0 with healthy status.
