import Foundation
import Combine

enum ServiceType: String, CaseIterable, Identifiable {
    case nginx
    case mariadb
    case php

    var id: String { rawValue }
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

@MainActor
final class ServiceManager: ObservableObject {
    @Published private(set) var statuses: [ServiceType: ServiceStatus] = [:]
    @Published private(set) var activePHPVersion: String
    @Published var lastMessage: String?
    @Published var lastError: String?

    private let config: FerroConfig
    private let runner: CommandRunner
    private var statusTimer: AnyCancellable?

    init(config: FerroConfig, runner: CommandRunner) {
        self.config = config
        self.runner = runner
        self.activePHPVersion = ServiceManager.readActivePHPVersion(config: config)
        Task {
            await refreshStatus()
        }
        statusTimer = Timer.publish(every: 5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { await self?.refreshStatus() }
            }
    }

    func refreshStatus() async {
        do {
            let result = try await runner.runFerrocTl(["status"])
            let parsed = parseStatusOutput(result.output)
            for status in parsed {
                statuses[status.service] = status
            }
            activePHPVersion = ServiceManager.readActivePHPVersion(config: config)
            lastError = nil
        } catch {
            lastError = "Status check failed: \(error)"
        }
    }

    func start(service: ServiceType) async {
        _ = await runCommand(["start", service.rawValue], successMessage: "Started \(service.rawValue)")
    }

    func stop(service: ServiceType) async {
        _ = await runCommand(["stop", service.rawValue], successMessage: "Stopped \(service.rawValue)")
    }

    func restart(service: ServiceType) async {
        _ = await runCommand(["restart", service.rawValue], successMessage: "Restarted \(service.rawValue)")
    }

    func switchPHP(to version: String) async {
        if await runCommand(["switch-php", version], successMessage: "Switched PHP to \(version)") {
            activePHPVersion = version
        }
    }

    func createVhost(host: String, docroot: String?) async -> Bool {
        var args = ["vhost", "create", host]
        if let docroot, !docroot.isEmpty {
            args.append(docroot)
        }
        return await runCommand(args, successMessage: "Created vhost for \(host)")
    }

    @discardableResult
    private func runCommand(_ arguments: [String], successMessage: String) async -> Bool {
        do {
            _ = try await runner.runFerrocTl(arguments)
            lastMessage = successMessage
            await refreshStatus()
            return true
        } catch {
            lastError = "Command failed: \(error)"
            return false
        }
    }

    private func parseStatusOutput(_ output: String) -> [ServiceStatus] {
        var statuses: [ServiceStatus] = []
        let lines = output.split(whereSeparator: \.isNewline).map { String($0) }
        for line in lines {
            let parts = line.split(separator: ":", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            let serviceName = parts[0].lowercased()
            guard let service = ServiceType(rawValue: serviceName) else { continue }
            let statePart = parts[1]
            let state: ServiceState
            if statePart.contains("running") {
                state = .running
            } else if statePart.contains("stopped") {
                state = .stopped
            } else {
                state = .unknown
            }
            let label = statePart.trimmingCharacters(in: .whitespaces)
            let status = ServiceStatus(service: service, state: state, label: label, timestamp: Date())
            statuses.append(status)
        }
        return statuses
    }

    private static func readActivePHPVersion(config: FerroConfig) -> String {
        let file = config.stateDir.appendingPathComponent("active_php_version")
        if let data = try? String(contentsOf: file).trimmingCharacters(in: .whitespacesAndNewlines), !data.isEmpty {
            return data
        }
        return config.defaultPHP
    }
}
