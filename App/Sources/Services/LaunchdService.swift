import Foundation
import Combine
import AppKit
import Darwin

@MainActor
final class LaunchdService: ObservableObject {
    @Published private(set) var statuses: [ServiceType: ServiceStatus] = [:]
    @Published private(set) var activePHPVersion: String
    @Published var lastMessage: String?
    @Published var lastError: String?

    private let config: EnvironmentConfig
    private let cliService: CLIService
    private var statusTimer: AnyCancellable?
    private var isRefreshing = false

    init(config: EnvironmentConfig, cliService: CLIService, autoRefresh: Bool = true) {
        self.config = config
        self.cliService = cliService
        self.activePHPVersion = LaunchdService.readActivePHPVersion(from: config)
        guard autoRefresh else { return }
        Task { await refreshStatus() }
        statusTimer = Timer.publish(every: 2.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { await self?.refreshStatus() }
            }
    }

    deinit {
        statusTimer?.cancel()
    }

    func refreshStatus(manual: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            let entries = try await fetchLaunchctlEntries()
            let activeVersion = LaunchdService.readActivePHPVersion(from: config)
            activePHPVersion = activeVersion
            let phpLabel = buildLabel(for: .php, phpVersion: activeVersion)
            let statusesByLabel = Dictionary(uniqueKeysWithValues: entries.map { ($0.label, $0) })

            var updated: [ServiceType: ServiceStatus] = [:]
            updated[.php] = makeStatus(
                for: .php,
                label: phpLabel,
                entry: statusesByLabel[phpLabel],
                additionalDetail: "Active PHP \(activeVersion)"
            )
            updated[.mariadb] = makeStatus(
                for: .mariadb,
                label: buildLabel(for: .mariadb),
                entry: statusesByLabel[buildLabel(for: .mariadb)]
            )
            updated[.nginx] = makeStatus(
                for: .nginx,
                label: buildLabel(for: .nginx),
                entry: statusesByLabel[buildLabel(for: .nginx)]
            )

            statuses = updated
            lastError = nil
            if manual {
                let formatter = DateFormatter()
                formatter.timeStyle = .medium
                formatter.dateStyle = .none
                lastMessage = "Status refreshed at \(formatter.string(from: Date()))"
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func start(service: ServiceType) async {
        setStatus(for: service, state: .running, detail: "Starting…")
        await runCommand(["start", service.rawValue], success: "Started \(service.displayName)")
    }

    func stop(service: ServiceType) async {
        setStatus(for: service, state: .stopped, detail: "Stopping…")
        await runCommand(["stop", service.rawValue], success: "Stopped \(service.displayName)")
    }

    func restart(service: ServiceType) async {
        setStatus(for: service, state: .restarting, detail: "Restarting…")
        await runCommand(["restart", service.rawValue], success: "Restarted \(service.displayName)")
    }

    @discardableResult
    func switchPHP(to version: String) async -> Bool {
        let ok = await runCommand(["switch-php", version], success: "Switched PHP to \(version)")
        if ok {
            activePHPVersion = version
        }
        return ok
    }

    @discardableResult
    func createVhost(host: String, docroot: String?) async -> Bool {
        var args = ["vhost", "add", host]
        if let docroot, !docroot.isEmpty {
            args.append(docroot)
        }
        return await runCommand(args, success: "Created vhost for \(host)")
    }

    func openAdminer() {
        guard config.adminerEnabled else { return }
        let host = "127.0.0.1"
        let urlString = "https://\(host):\(config.httpsPort)/adminer/"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    func openWebroot() {
        NSWorkspace.shared.open(config.webroot)
    }

    func runDiagnostics() async -> String? {
        do {
            let result = try await cliService.runDiagnose()
            lastMessage = "Diagnostics completed"
            lastError = nil
            return result.output
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    private func runCommand(_ arguments: [String], success: String) async -> Bool {
        do {
            _ = try await cliService.run(arguments)
            lastMessage = success
            lastError = nil
            await refreshStatus()
            return true
        } catch {
            lastError = error.localizedDescription
            await refreshStatus()
            return false
        }
    }

    private static func readActivePHPVersion(from config: EnvironmentConfig) -> String {
        if let contents = try? String(contentsOf: config.activePHPStateFile).trimmingCharacters(in: .whitespacesAndNewlines), !contents.isEmpty {
            return contents
        }
        return config.defaultPHP
    }

    private func fetchLaunchctlEntries() async throws -> [LaunchctlEntry] {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = ["list"]
            let domain = config.launchdDomain

            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            process.terminationHandler = { proc in
                let outputData = stdout.fileHandleForReading.readDataToEndOfFile()
                let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: outputData, encoding: .utf8) ?? ""
                let errorText = String(data: errorData, encoding: .utf8) ?? ""

                if proc.terminationStatus == 0 {
                    let entries = LaunchdService.parseLaunchctlList(output, domain: domain)
                    continuation.resume(returning: entries)
                } else {
                    let message = errorText.isEmpty ? output : errorText
                    continuation.resume(throwing: CommandExecutionError.processFailure(exitCode: proc.terminationStatus, output: message))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: CommandExecutionError.runtime("Unable to query launchctl: \(error.localizedDescription)"))
            }
        }
    }

    nonisolated private static func parseLaunchctlList(_ text: String, domain: String) -> [LaunchctlEntry] {
        text
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> LaunchctlEntry? in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                let parts = trimmed.split(maxSplits: 2, whereSeparator: { $0.isWhitespace }).map(String.init)
                guard parts.count == 3, parts[0] != "PID" else { return nil }

                let pid = Int(parts[0]).flatMap(Int32.init)
                let status = Int(parts[1]).flatMap(Int32.init) ?? 0
                let label = parts[2]
                guard label.contains(domain) else { return nil }
                return LaunchctlEntry(pid: pid, status: status, label: label)
            }
    }

    private func makeStatus(for service: ServiceType, label: String, entry: LaunchctlEntry?, additionalDetail: String? = nil) -> ServiceStatus {
        let state: ServiceState
        let detail: String

        if let entry {
            if let pid = entry.pid, pid > 0 {
                state = .running
                detail = "PID \(pid) • \(label)"
            } else {
                state = .stopped
                detail = "Not running • exit \(entry.status)"
            }
        } else {
            state = .stopped
            detail = "Not loaded • \(label)"
        }

        var finalState: ServiceState = state
        var finalDetail: String
        if let additionalDetail {
            finalDetail = "\(additionalDetail) • \(detail)"
        } else {
            finalDetail = detail
        }

        if finalState != .running, let fallback = detectManagedProcess(for: service) {
            finalState = .running
            finalDetail = "PID \(fallback) • \(label)"
        }

        return ServiceStatus(service: service, state: finalState, label: finalDetail, timestamp: Date())
    }

    private func buildLabel(for service: ServiceType, phpVersion: String? = nil) -> String {
        switch service {
        case .php:
            let version = (phpVersion ?? activePHPVersion).replacingOccurrences(of: ".", with: "")
            return "\(config.launchdDomain).php\(version)"
        case .mariadb:
            return "\(config.launchdDomain).mariadb"
        case .nginx:
            return "\(config.launchdDomain).nginx"
        }
    }

    private func setStatus(for service: ServiceType, state: ServiceState, detail: String) {
        let baseDetail: String
        switch service {
        case .php:
            baseDetail = "Active PHP \(activePHPVersion) • \(detail)"
        case .mariadb, .nginx:
            baseDetail = detail
        }
        statuses[service] = ServiceStatus(service: service, state: state, label: baseDetail, timestamp: Date())
    }

    func pollStatus() async {
        await refreshStatus(manual: true)
    }
    private func detectManagedProcess(for service: ServiceType) -> Int32? {
        switch service {
        case .nginx:
            return pidFromFile(config.nginxPidFile)
        case .mariadb:
            return pidFromPgrep("mariadbd")
        case .php:
            return pidFromPgrep("php-fpm: master process")
        }
    }

    private func pidFromFile(_ url: URL) -> Int32? {
        guard let raw = try? String(contentsOf: url).trimmingCharacters(in: .whitespacesAndNewlines), let value = Int32(raw) else {
            return nil
        }
        return kill(value, 0) == 0 ? value : nil
    }

    private func pidFromPgrep(_ pattern: String) -> Int32? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        process.arguments = ["-n", "-f", pattern]
        let pipe = Pipe()
        process.standardOutput = pipe
        do {
            try process.run()
        } catch {
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let value = Int32(text) else {
            return nil
        }
        return kill(value, 0) == 0 ? value : nil
    }
}

private struct LaunchctlEntry {
    let pid: Int32?
    let status: Int32
    let label: String
}
