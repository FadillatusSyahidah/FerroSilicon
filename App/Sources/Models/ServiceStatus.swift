import Foundation

enum ServiceType: String, CaseIterable, Identifiable {
    case nginx
    case mariadb
    case php

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nginx: return "Nginx"
        case .mariadb: return "MariaDB"
        case .php: return "PHP-FPM"
        }
    }
}

enum ServiceState: String {
    case running
    case stopped
    case unknown
}

struct ServiceStatus: Identifiable {
    let id = UUID()
    let service: ServiceType
    let state: ServiceState
    let label: String
    let timestamp: Date
}

enum LogTarget: String, CaseIterable, Identifiable {
    case nginxError = "Nginx Error"
    case nginxAccess = "Nginx Access"
    case mariadb = "MariaDB"
    case php = "PHP-FPM"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .nginxError: return "flame"
        case .nginxAccess: return "list.bullet.rectangle"
        case .mariadb: return "database"
        case .php: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

struct CommandResult {
    let output: String
    let error: String
    let exitStatus: Int32
}

enum CommandExecutionError: Error, CustomStringConvertible {
    case processFailure(exitCode: Int32, output: String)
    case runtime(String)

    var description: String {
        switch self {
        case let .processFailure(code, output):
            return "Process failed with exit code \(code): \(output)"
        case let .runtime(message):
            return message
        }
    }
}

struct EnvironmentConfig {
    let envURL: URL
    let values: [String: String]

    private var fileManager: FileManager { .default }

    var stackHome: URL {
        if let path = values["STACK_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".ferrosilicon")
    }

    var runtimeDir: URL { stackHome.appendingPathComponent("runtime") }
    var configDir: URL { stackHome.appendingPathComponent("config") }
    var runDir: URL { runtimeDir.appendingPathComponent("run") }
    var logDir: URL { runtimeDir.appendingPathComponent("logs") }
    var phpLogDir: URL { logDir.appendingPathComponent("php") }
    var nginxLogDir: URL { logDir.appendingPathComponent("nginx") }
    var mariadbLogDir: URL { logDir.appendingPathComponent("mariadb") }
    var webroot: URL { runtimeDir.appendingPathComponent("webroot") }
    var stateDir: URL { runtimeDir.appendingPathComponent("state") }
    var tlsDir: URL { runtimeDir.appendingPathComponent("certs") }
    var adminerDir: URL { webroot.appendingPathComponent("adminer") }
    var launchdDir: URL { stackHome.appendingPathComponent("launchd") }

    var projectRoot: URL { resolveProjectRoot() }

    var ferroctlPath: URL { resolveFerroctlPath() }

    var availablePHP: [String] {
        if let raw = values["STACK_PHP_SUPPORTED"], !raw.isEmpty {
            return raw.split(separator: " ").map { String($0) }
        }
        return ["8.2", "8.3"]
    }

    var defaultPHP: String {
        values["STACK_PHP_VERSION"].flatMap { !$0.isEmpty ? $0 : nil } ?? "8.3"
    }

    var launchdDomain: String {
        values["STACK_LAUNCHD_DOMAIN"] ?? "dev.ferrosilicon"
    }

    var serverName: String {
        values["STACK_DEFAULT_DOMAIN"] ?? "local.dev"
    }

    var httpPort: String {
        values["STACK_HTTP_PORT"] ?? "8080"
    }

    var httpsPort: String {
        values["STACK_HTTPS_PORT"] ?? "8443"
    }

    var adminerFilename: String {
        values["STACK_ADMINER_FILENAME"] ?? "adminer.php"
    }

    var adminerEnabled: Bool {
        (values["STACK_ENABLE_ADMINER"] ?? "0").trimmingCharacters(in: .whitespacesAndNewlines) != "0"
    }

    var nginxErrorLog: URL { nginxLogDir.appendingPathComponent("error.log") }
    var nginxAccessLog: URL { nginxLogDir.appendingPathComponent("access.log") }
    var mariadbLog: URL { mariadbLogDir.appendingPathComponent("mariadb.log") }

    var activePHPStateFile: URL {
        stateDir.appendingPathComponent("active_php_version")
    }

    func logURL(for target: LogTarget, activePHPVersion: String) -> URL {
        switch target {
        case .nginxError:
            return nginxErrorLog
        case .nginxAccess:
            return nginxAccessLog
        case .mariadb:
            return mariadbLog
        case .php:
            let suffix = activePHPVersion.replacingOccurrences(of: ".", with: "")
            return phpLogDir.appendingPathComponent("php\(suffix)-php.log")
        }
    }

    func phpSocketPath(for version: String) -> URL {
        let short = version.replacingOccurrences(of: ".", with: "")
        return runDir.appendingPathComponent("php\(short)-fpm.sock")
    }

    private func resolveProjectRoot() -> URL {
        let fm = fileManager
        var candidates: [URL] = []

        if let explicit = values["STACK_PROJECT_ROOT"], !explicit.isEmpty {
            candidates.append(URL(fileURLWithPath: explicit))
        }

        candidates.append(envURL.deletingLastPathComponent())

        if let stackHomeValue = values["STACK_HOME"], !stackHomeValue.isEmpty {
            candidates.append(URL(fileURLWithPath: stackHomeValue))
        }

        if let bundleURL = Bundle.main.resourceURL {
            var current = bundleURL
            for _ in 0..<5 {
                current = current.deletingLastPathComponent()
                candidates.append(current)
            }
        }

        candidates.append(fm.homeDirectoryForCurrentUser.appendingPathComponent("Dev/FerroSilicon"))

        for candidate in candidates {
            let cliPath = candidate.appendingPathComponent("scripts/ferroctl")
            if fm.fileExists(atPath: cliPath.path) {
                return candidate
            }
        }

        return candidates.first(where: { fm.fileExists(atPath: $0.path) }) ?? fm.homeDirectoryForCurrentUser
    }

    private func resolveFerroctlPath() -> URL {
        if let explicit = values["STACK_FERROCTL_PATH"], !explicit.isEmpty {
            return URL(fileURLWithPath: explicit)
        }

        let fm = fileManager
        let candidates: [URL] = [
            envURL.deletingLastPathComponent().appendingPathComponent("scripts/ferroctl"),
            projectRoot.appendingPathComponent("scripts/ferroctl"),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Dev/FerroSilicon/scripts/ferroctl")
        ]

        for candidate in candidates where fm.fileExists(atPath: candidate.path) {
            return candidate
        }

        return projectRoot.appendingPathComponent("scripts/ferroctl")
    }
}

struct EnvironmentConfigLoader {
    func load() throws -> EnvironmentConfig {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default
        var candidates: [URL] = []

        if let explicit = env["STACK_ENV_PATH"], !explicit.isEmpty {
            candidates.append(URL(fileURLWithPath: explicit))
        }

        if let stackHome = env["STACK_HOME"], !stackHome.isEmpty {
            candidates.append(URL(fileURLWithPath: stackHome).appendingPathComponent(".env"))
        }

        if let projectRoot = env["STACK_PROJECT_ROOT"], !projectRoot.isEmpty {
            candidates.append(URL(fileURLWithPath: projectRoot).appendingPathComponent(".env"))
        }

        let home = fm.homeDirectoryForCurrentUser
        candidates.append(home.appendingPathComponent("Dev/FerroSilicon/.env"))
        candidates.append(home.appendingPathComponent(".ferrosilicon/.env"))

        if let bundleURL = Bundle.main.resourceURL {
            var current = bundleURL
            for _ in 0..<4 {
                current = current.deletingLastPathComponent()
                candidates.append(current.appendingPathComponent(".env"))
            }
        }

        for candidate in candidates {
            if fm.fileExists(atPath: candidate.path) {
                let map = parseEnvFile(at: candidate)
                return EnvironmentConfig(envURL: candidate, values: map)
            }
        }

        throw CommandExecutionError.runtime("Unable to locate FerroSilicon .env file")
    }

    private func parseEnvFile(at url: URL) -> [String: String] {
        guard let raw = try? String(contentsOf: url) else { return [:] }
        var result: [String: String] = [:]
        let processEnv = ProcessInfo.processInfo.environment

        raw.enumerateLines { line, _ in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return }
            let parts = trimmed.split(separator: "=", maxSplits: 1).map { String($0) }
            guard parts.count == 2 else { return }
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            var value = parts[1].trimmingCharacters(in: .whitespaces)

            if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            } else if value.hasPrefix("'") && value.hasSuffix("'") && value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }

            value = expand(value: value, using: result, processEnv: processEnv)
            result[key] = value
        }

        return result
    }

    private func expand(value: String, using current: [String: String], processEnv: [String: String]) -> String {
        var expanded = value
        let pattern = #"\$\{([A-Za-z0-9_]+)\}"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
            while true {
                let range = NSRange(expanded.startIndex..<expanded.endIndex, in: expanded)
                guard let match = regex.firstMatch(in: expanded, options: [], range: range) else { break }
                guard match.numberOfRanges == 2, let nameRange = Range(match.range(at: 1), in: expanded) else { break }
                let name = String(expanded[nameRange])
                let replacement = current[name] ?? processEnv[name] ?? ""
                if let fullRange = Range(match.range(at: 0), in: expanded) {
                    expanded.replaceSubrange(fullRange, with: replacement)
                } else {
                    break
                }
            }
        }
        return expanded.replacingOccurrences(of: "~", with: FileManager.default.homeDirectoryForCurrentUser.path)
    }
}
