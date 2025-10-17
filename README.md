# FerroSilicon

FerroSilicon is a native macOS development stack tailored for Apple Silicon machines on macOS 14 and 15. It bundles Nginx, multi-version PHP-FPM (8.2 & 8.3), MariaDB, mkcert-backed TLS, a SwiftUI control center, and a companion CLI. Services run as user launchd agents, bind to localhost, and follow a predictable filesystem layout under `${STACK_HOME}`.

## Features

- **Nginx** with mirrored `sites-available/sites-enabled`, automatic TLS, and logs in `${STACK_HOME}/var/log/nginx`.
- **PHP-FPM** dual pools (8.2 & 8.3) with configurable process manager settings and per-version sockets/logs in `${STACK_HOME}/var/run` and `${STACK_HOME}/var/log/php-fpm`.
- **MariaDB** local-only instance using `${STACK_HOME}/var/db` with tuned InnoDB settings.
- **mkcert** automation for certificates stored in `${STACK_HOME}/etc/ssl`.
- **SwiftUI control center** (`App/FerroSilicon.xcodeproj`) and **CLI** (`scripts/ferroctl`) sharing the same `.env` contract.
- **Launchd agents** located at `${STACK_HOME}/launchd` for nginx, MariaDB, and each PHP version.

## Repository Structure

```
FerroSilicon/
  README.md
  LICENSE
  .env.example
  scripts/
    bootstrap.sh
    ferroctl
    diagnose.sh
    mkcert-setup.sh
  config/
    nginx/
      nginx.conf
      fastcgi_params
      mime.types
      sites-available/default.conf
      sites-available/template.conf
    php/8.2/php.ini
    php/8.2/php-fpm.d/www.conf
    php/8.3/php.ini
    php/8.3/php-fpm.d/www.conf
    mariadb/my.cnf
    launchd/user/
      dev.ferrosilicon.nginx.plist
      dev.ferrosilicon.php82.plist
      dev.ferrosilicon.php83.plist
      dev.ferrosilicon.mariadb.plist
    mkcert/hosts.txt
  App/
    FerroSilicon.xcodeproj
    Sources/
      AppMain.swift
      Views/
        DashboardView.swift
        LogsView.swift
        VhostWizardView.swift
        SettingsView.swift
      Services/
        LaunchdService.swift
        CLIService.swift
        TailService.swift
      Models/
        ServiceStatus.swift
  webroot/
    public/index.php
    adminer/.gitkeep
```

Templates under `config/` use `${STACK_…}` placeholders and are rendered into `${STACK_HOME}/etc` by `scripts/bootstrap.sh`. Runtime assets (logs, sockets, databases) live beneath `${STACK_HOME}/var`.

## Prerequisites

- macOS 14 or 15 on Apple Silicon (ARM64)
- Homebrew installed at `/opt/homebrew`
- Xcode 15 or newer for the SwiftUI app

## Getting Started

1. Copy and customise the environment file:
   ```sh
   cp .env.example .env
   ```
2. Bootstrap the stack (installs brew packages, renders configs, provisions TLS, loads launchd):
   ```sh
   ./scripts/bootstrap.sh
   ```
3. Manage services from the CLI:
   ```sh
   ./scripts/ferroctl status
   ./scripts/ferroctl restart nginx
   ./scripts/ferroctl switch-php 8.3
   ./scripts/ferroctl vhost create project.local ~/Sites/project
   ```
4. Open `App/FerroSilicon.xcodeproj`, select the **FerroSilicon** scheme, and run the SwiftUI dashboard for GUI control, log tails, and vhost provisioning.

## CLI (`scripts/ferroctl`)

The CLI understands the same `.env` contract used by bootstrap:

- `start|stop|restart [nginx|mariadb|php]`
- `status` — launchd state summary
- `switch-php <version>` — toggles the active PHP-FPM pool and updates `.env`
- `vhost create <host> [docroot]` — generates an SSL-enabled vhost and reloads Nginx
- `vhost list` — lists definitions under `${STACK_HOME}/etc/nginx/sites-available`

## Diagnostics & TLS

- `scripts/diagnose.sh` prints environment details, launchd state, nginx config test output, and recent log tails.
- `scripts/mkcert-setup.sh` regenerates certificates defined by `${STACK_MKCERT_HOSTS}` into `${STACK_HOME}/etc/ssl`.

## SwiftUI App Highlights

- Start/stop/restart cards for each service with health indicators
- PHP version switching between 8.2 and 8.3
- Realtime log tails for nginx, PHP-FPM, and MariaDB
- mkcert-backed vhost wizard and quick links (Adminer, webroot)
- Settings panel showing resolved filesystem paths and ports

## Next Steps

- Place your projects under `${STACK_HOME}/var/www` (default document root in `var/www/public`).
- Use `ferroctl vhost create` to add new domains; remember to update `/etc/hosts`.
- Extend the SwiftUI app or CLI—both operate entirely through the `.env` configuration surface.
