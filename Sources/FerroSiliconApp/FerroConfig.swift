import Foundation

struct FerroConfig {
    let envURL: URL
    let values: [String: String]

    var baseDir: URL { url(for: "FERRO_BASE_DIR") }
    var stateDir: URL { url(for: "FERRO_STATE_DIR") }
    var logDir: URL { url(for: "FERRO_LOG_DIR") }
    var phpLogDir: URL { url(for: "FERRO_PHP_LOG_DIR") }
    var nginxErrorLog: URL { fileURL(for: "FERRO_NGINX_ERROR_LOG") }
    var nginxAccessLog: URL { fileURL(for: "FERRO_NGINX_ACCESS_LOG") }
    var mariadbLog: URL { fileURL(for: "FERRO_DB_LOG") }
    var tlsDir: URL { url(for: "FERRO_TLS_CERT_DIR") }
    var webroot: URL { url(for: "FERRO_WEBROOT") }
    var ferroctlPath: URL {
        if let path = values["FERROCTL_PATH"] {
            return URL(fileURLWithPath: path)
        }
        let defaultPath = url(for: "FERRO_PROJECT_ROOT").appendingPathComponent("scripts/ferroctl")
        return defaultPath
    }
    var phpVersions: [String] {
        values["FERRO_AVAILABLE_PHP"]?
            .split(separator: " ")
            .map { String($0) } ?? []
    }
    var defaultPHP: String {
        values["FERRO_DEFAULT_PHP"] ?? (phpVersions.first ?? "8.2")
    }
    var serverName: String { values["FERRO_SERVER_NAME"] ?? "ferro.local" }
    var httpPort: String { values["FERRO_HTTP_PORT"] ?? "8080" }
    var httpsPort: String { values["FERRO_HTTPS_PORT"] ?? "8443" }
    var adminerFilename: String { values["FERRO_ADMINER_FILENAME"] ?? "adminer.php" }

    private func url(for key: String) -> URL {
        if let path = values[key] {
            return URL(fileURLWithPath: path)
        }
        return URL(fileURLWithPath: "/tmp")
    }

    private func fileURL(for key: String) -> URL {
        url(for: key)
    }
}

enum FerroConfigError: Error {
    case envNotFound
}

struct FerroConfigLoader {
    func load() throws -> FerroConfig {
        let env = ProcessInfo.processInfo.environment
        let fm = FileManager.default
        var candidates: [URL] = []

        if let explicit = env["FERRO_ENV_PATH"], !explicit.isEmpty {
            candidates.append(URL(fileURLWithPath: explicit))
        }

        if let projectRoot = env["FERRO_PROJECT_ROOT"], !projectRoot.isEmpty {
            candidates.append(URL(fileURLWithPath: projectRoot).appendingPathComponent(".env"))
        }

        let defaultProject = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Dev")
            .appendingPathComponent("FerroSilicon")
            .appendingPathComponent(".env")
        candidates.append(defaultProject)

        let homeEnv = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".ferrosilicon")
            .appendingPathComponent(".env")
        candidates.append(homeEnv)

        for candidate in candidates {
            if fm.fileExists(atPath: candidate.path) {
                let map = parseEnvFile(at: candidate)
                return FerroConfig(envURL: candidate, values: map)
            }
        }

        throw FerroConfigError.envNotFound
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

            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            } else if value.hasPrefix("'"), value.hasSuffix("'"), value.count >= 2 {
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
                guard match.numberOfRanges == 2,
                      let nameRange = Range(match.range(at: 1), in: expanded) else { break }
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

