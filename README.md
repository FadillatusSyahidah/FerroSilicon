# FerroSilicon

FerroSilicon is a native macOS development stack tailored for Apple Silicon machines on macOS 14 and 15. It bundles Nginx, PHP-FPM (8.2 & 8.3), MariaDB, mkcert-powered HTTPS, a SwiftUI control center, and a companion CLI. Every service runs as a user launchd agent, binds to localhost by default, and can be tuned through a single `.env` file.

## Features

- **Nginx** with HTTP (8080) and HTTPS (8443) listeners, `sites-available/sites-enabled` layout, and automatic TLS certificates via mkcert.
- **PHP-FPM** dual-version pools (8.2, 8.3) with one-click switching and dedicated configuration per version.
- **MariaDB** local-only database with opinionated defaults and log capture.
- **mkcert tooling** for transparent certificate authority installation and per-vhost certificate generation.
- **SwiftUI app** (`App/FerroSilicon.xcodeproj`) offering service controls, realtime logs, a vhost wizard, and quick shortcuts.
- **CLI (`scripts/ferroctl`)** to script service lifecycle, PHP switching, and vhost creation.
- **Diagnostic helpers** including `scripts/diagnose.sh` and `scripts/mkcert-setup.sh` for deep dives.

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
    nginx/nginx.conf
    nginx/fastcgi_params
    nginx/sites-available/default.conf
    nginx/sites-available/template.conf
    php/8.3/php.ini
    php/8.3/php-fpm.conf
    php/8.3/php-fpm.d/www.conf
    php/8.2/php.ini
    php/8.2/php-fpm.conf
    php/8.2/php-fpm.d/www.conf
    mariadb/my.cnf
    launchd/user/dev.ferrosilicon.nginx.plist
    launchd/user/dev.ferrosilicon.php83.plist
    launchd/user/dev.ferrosilicon.php82.plist
    launchd/user/dev.ferrosilicon.mariadb.plist
    mkcert/hosts.txt
  runtime/                  # created at runtime (pid, socket, log, db)
  webroot/
    public/index.php
    adminer/.gitkeep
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
```

## Prerequisites

- macOS 14 or 15 on Apple Silicon (ARM64)
- Homebrew installed at `/opt/homebrew`
- Xcode 15 or newer for building the SwiftUI control app

## Getting Started

1. Copy the environment template and adjust values to match your preferences (ports, paths, hostnames):
   ```sh
   cp .env.example .env
   ```
2. Bootstrap the toolchain. This installs Homebrew dependencies, renders configuration, provisions TLS, and loads launchd agents:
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
4. Open `App/FerroSilicon.xcodeproj` in Xcode, choose the **FerroSilicon** scheme, and run the SwiftUI app to access the dashboard, log viewer, vhost wizard, and quick shortcuts.

## CLI Overview (`scripts/ferroctl`)

The CLI loads the same `.env` file as the bootstrapper. Commands include:

- `start|stop|restart [nginx|mariadb|php]`
- `status` — prints launchd status for each service
- `switch-php <version>` — toggles the active PHP-FPM pool and updates `.env`
- `vhost create <host> [docroot]` — provisions a TLS-enabled vhost and reloads Nginx
- `vhost list` — lists available site definitions under `sites-available`

## Diagnostics & TLS

- `scripts/diagnose.sh` surfaces environment details, launchd state, and tail snippets from the key logs.
- `scripts/mkcert-setup.sh` can be rerun independently to refresh TLS assets defined in `.env`.

## SwiftUI App Highlights

The dashboard groups daily workflows:

- **Service cards** with start/stop/restart controls and health indicators
- **PHP switcher** toggling between 8.2 and 8.3 instantly
- **Logs tab** tailing Nginx error/access, PHP-FPM, and MariaDB logs in real time
- **Vhost wizard** that issues mkcert certificates, writes site configs, and reloads Nginx
- **Settings tab** surfacing resolved configuration paths and ports

## Next Steps

- Add your projects under the configured `webroot` (default: `${STACK_HOME}/runtime/webroot`).
- Use `ferroctl vhost create` to spin up additional domains, then update `/etc/hosts` as needed.
- Iterate on the SwiftUI control panel or CLI to suit your workflow—both defer to the `.env` contract for configuration.

> **Note**: All placeholders of the form `${VAR}` inside configuration files are resolved by `scripts/bootstrap.sh` using the active `.env`. Update `.env` and rerun bootstrap whenever you need to regenerate configurations.
