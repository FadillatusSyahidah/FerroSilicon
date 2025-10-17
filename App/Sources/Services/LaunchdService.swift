import Foundation
import Combine
import AppKit

@MainActor
final class LaunchdService: ObservableObject {
    @Published private(set) var statuses: [ServiceType: ServiceStatus] = [:]
    @Published private(set) var activePHPVersion: String
    @Published var lastMessage: String?
    @Published var lastError: String?

    private let config: EnvironmentConfig
    private let cliService: CLIService
    private var statusTimer: AnyCancellable?

    init(config: EnvironmentConfig, cliService: CLIService, autoRefresh: Bool = true) {
        self.config = config
        self.cliService = cliService
        self.activePHPVersion = LaunchdService.readActivePHPVersion(from: config)
        guard autoRefresh else { return }
        Task { await refreshStatus() }
        statusTimer = Timer.publish(every: 5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { await self?.refreshStatus() }
            }
    }

    deinit {
        statusTimer?.cancel()
    }

    func refreshStatus() async {
        do {
            let result = try await cliService.run(["status"])
            let parsed = parseStatusOutput(result.output)
            parsed.forEach { statuses[$0.service] = $0 }
            activePHPVersion = LaunchdService.readActivePHPVersion(from: config)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func start(service: ServiceType) async {
        await runCommand(["start", service.rawValue], success: "Started \(service.displayName)")
    }

    func stop(service: ServiceType) async {
        await runCommand(["stop", service.rawValue], success: "Stopped \(service.displayName)")
    }

    func restart(service: ServiceType) async {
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
        var args = ["vhost", "create", host]
        if let docroot, !docroot.isEmpty {
            args.append(docroot)
        }
        return await runCommand(args, success: "Created vhost for \(host)")
    }

    func openAdminer() {
        guard config.adminerEnabled else { return }
        let urlString = "https://\(config.serverName):\(config.httpsPort)/\(config.adminerFilename)"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    func openWebroot() {
        NSWorkspace.shared.open(config.webroot)
    }

    @discardableResult
    private func runCommand(_ arguments: [String], success: String) async -> Bool {
        do {
            _ = try await cliService.run(arguments)
            lastMessage = success
            await refreshStatus()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    private func parseStatusOutput(_ output: String) -> [ServiceStatus] {
        output.split(whereSeparator: \.isNewline)
            .map { String($0) }
            .compactMap { line -> ServiceStatus? in
                let parts = line.split(separator: ":", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2,
                      let service = ServiceType(rawValue: parts[0].lowercased()) else {
                    return nil
                }
                let detail = parts[1]
                let state: ServiceState
                if detail.contains("running") {
                    state = .running
                } else if detail.contains("stopped") {
                    state = .stopped
                } else {
                    state = .unknown
                }
                return ServiceStatus(service: service, state: state, label: detail, timestamp: Date())
            }
    }

    private static func readActivePHPVersion(from config: EnvironmentConfig) -> String {
        if let contents = try? String(contentsOf: config.activePHPStateFile).trimmingCharacters(in: .whitespacesAndNewlines), !contents.isEmpty {
            return contents
        }
        return config.defaultPHP
    }
}
