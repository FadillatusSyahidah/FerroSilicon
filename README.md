# FerroSilicon

FerroSilicon is a self-contained local PHP development stack optimized for Apple Silicon Macs on macOS 14 and 15. It ships with multi-version PHP via PHP-FPM (8.2 and 8.3), Nginx, MariaDB, mkcert-powered TLS, a SwiftUI control panel, and a CLI utility. All services run as user-managed launchd agents and bind to localhost-only ports by default.

## Requirements

- macOS 14 or 15 on Apple Silicon (ARM64)
- Xcode 15 or later (for building the SwiftUI app)
- Homebrew installed at `/opt/homebrew`

## Quick Start

1. Copy the environment template and adjust values as needed:
   ```sh
   cp .env.example .env
   ```
2. Run the bootstrap script to install Homebrew dependencies, generate TLS trust, and load launch agents:
   ```sh
   ./bootstrap.sh
   ```
3. Build and launch the SwiftUI control panel from Xcode, or use the CLI to manage services:
   ```sh
   ./scripts/ferroctl status
   ```

## Components

- **Nginx** reverse proxy with HTTP (8080) and HTTPS (8443) bindings.
- **PHP-FPM** 8.2 and 8.3 pools; one active version at a time.
- **MariaDB** single-instance database server on 127.0.0.1:3306.
- **mkcert** automated local CA generation and certificate provisioning.
- **SwiftUI app** (`Package.swift`) for service control, log tailing, vhost wizard, and shortcuts to Adminer/webroot.
- **CLI (`scripts/ferroctl`)** to start/stop/restart services, switch PHP versions, and manage vhosts.

## Layout

```
bootstrap.sh          # One-stop installer and launchd loader
.env.example          # Default configuration values
config/               # Service configuration templates
  nginx/
  php/8.2/
  php/8.3/
  mariadb/
  mkcert/
launchd/              # LaunchAgent property lists (plist)
scripts/ferroctl      # CLI utility for service management
Sources/FerroSiliconApp  # SwiftUI control panel
```

## Environment Configuration

All tunable values live in `.env`. The bootstrap script sources this file and propagates values to generated configs. Customize ports, hostnames, filesystem paths, and PHP default version to suit your setup.

## CLI (`ferroctl`)

Run `./scripts/ferroctl` to manage services:

```
./scripts/ferroctl status
./scripts/ferroctl start nginx
./scripts/ferroctl switch-php 8.3
./scripts/ferroctl vhost create project.local ~/Sites/project
```

The CLI expects the `.env` file at the project root or `${HOME}/.ferrosilicon/.env` (populated by `bootstrap.sh`).

## SwiftUI App

Open `Package.swift` in Xcode 15+ and select the **FerroSiliconApp** scheme. The app provides:

- Start/stop/restart controls for each service
- PHP version switching
- Real-time log tailing (Nginx, PHP-FPM, MariaDB)
- Virtual host wizard with mkcert-backed TLS
- Quick actions to open Adminer and the shared webroot

The app uses the same `.env` file as the CLI, so ensure `bootstrap.sh` has been run first.

## Philosophy

1. **Simple by default** – install once, run daily. Default settings bind to localhost and avoid privilege escalation.
2. **Powerful on demand** – services remain configurable via `.env`, template overrides, and the vhost wizard.
3. **Native experience** – launchd keeps services consistent with macOS conventions; SwiftUI control panel provides a friendly face, and `ferroctl` offers automation.
