import SwiftUI
import AppKit

enum LogTarget: String, CaseIterable, Identifiable {
    case nginxError = "Nginx Error"
    case nginxAccess = "Nginx Access"
    case mariadb = "MariaDB"
    case php = "PHP-FPM"

    var id: String { rawValue }

    func url(config: FerroConfig, activePHP: String) -> URL {
        switch self {
        case .nginxError:
            return config.nginxErrorLog
        case .nginxAccess:
            return config.nginxAccessLog
        case .mariadb:
            return config.mariadbLog
        case .php:
            let versionSuffix = activePHP.replacingOccurrences(of: ".", with: "")
            return config.phpLogDir.appendingPathComponent("php\(versionSuffix)-php.log")
        }
    }
}

struct ContentView: View {
    @StateObject private var manager: ServiceManager
    @StateObject private var logTailer: LogTailer

    @State private var selectedLog: LogTarget
    @State private var vhostHost: String = ""
    @State private var vhostDocroot: String = ""
    @State private var isPerformingAction = false

    private let config: FerroConfig

    init(config: FerroConfig, runner: CommandRunner) {
        _manager = StateObject(wrappedValue: ServiceManager(config: config, runner: runner))
        let defaultLog = LogTarget.nginxError
        _selectedLog = State(initialValue: defaultLog)
        _logTailer = StateObject(wrappedValue: LogTailer(initialURL: defaultLog.url(config: config, activePHP: config.defaultPHP)))
        self.config = config
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerView
            serviceStatusSection
            phpSwitcher
            logViewer
            vhostWizard
            actionButtons
        }
        .padding(24)
        .frame(minWidth: 900, minHeight: 700)
        .onChange(of: selectedLog) { newValue in
            updateLog(to: newValue)
        }
        .onChange(of: manager.activePHPVersion) { _ in
            updateLog(to: selectedLog)
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FerroSilicon Control Center")
                .font(.largeTitle)
                .bold()
            Text("Manage your Apple Silicon local stack.")
                .foregroundStyle(.secondary)
            if let message = manager.lastMessage {
                Text(message)
                    .foregroundStyle(.green)
                    .font(.subheadline)
            }
            if let error = manager.lastError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
        }
    }

    private var serviceStatusSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Services")
                .font(.title2)
                .bold()

            ForEach(ServiceType.allCases) { service in
                HStack {
                    statusIndicator(for: service)
                    Spacer()
                    Button("Start") {
                        performAction { await manager.start(service: service) }
                    }
                    .disabled(isPerformingAction)

                    Button("Stop") {
                        performAction { await manager.stop(service: service) }
                    }
                    .disabled(isPerformingAction)

                    Button("Restart") {
                        performAction { await manager.restart(service: service) }
                    }
                    .disabled(isPerformingAction)
                }
                Divider()
            }
        }
    }

    private var phpSwitcher: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PHP Version")
                .font(.title2)
                .bold()

            Picker("Active PHP", selection: $manager.activePHPVersion) {
                ForEach(config.phpVersions, id: \.self) { version in
                    Text(version).tag(version)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: manager.activePHPVersion) { newValue in
                performAction { await manager.switchPHP(to: newValue) }
            }
        }
    }

    private var logViewer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Logs")
                    .font(.title2)
                    .bold()
                Spacer()
                Picker("Log", selection: $selectedLog) {
                    ForEach(LogTarget.allCases) { target in
                        Text(target.rawValue).tag(target)
                    }
                }
                .pickerStyle(.menu)
            }

            ScrollView {
                Text(logTailer.displayedText)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.textBackgroundColor))
                    .cornerRadius(8)
            }
            .frame(height: 220)
        }
    }

    private var vhostWizard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Virtual Host Wizard")
                .font(.title2)
                .bold()

            TextField("Hostname (e.g. project.local)", text: $vhostHost)
                .textFieldStyle(.roundedBorder)

            TextField("Document root (optional)", text: $vhostDocroot)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Create Vhost") {
                    createVhost()
                }
                .disabled(vhostHost.isEmpty || isPerformingAction)
                Spacer()
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 16) {
            Button("Open Adminer") {
                openAdminer()
            }
            Button("Open Webroot") {
                openWebroot()
            }
            Spacer()
        }
    }

    private func performAction(_ operation: @escaping () async -> Void) {
        isPerformingAction = true
        Task {
            await operation()
            await MainActor.run {
                isPerformingAction = false
            }
        }
    }

    private func statusIndicator(for service: ServiceType) -> some View {
        let status = manager.statuses[service]
        let color: Color
        switch status?.state {
        case .running:
            color = .green
        case .stopped:
            color = .orange
        default:
            color = .gray
        }
        return HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
            VStack(alignment: .leading) {
                Text(service.rawValue.capitalized)
                    .font(.headline)
                Text(status?.label ?? "unknown")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
    }

    private func updateLog(to target: LogTarget) {
        let url = target.url(config: config, activePHP: manager.activePHPVersion)
        Task { await logTailer.updateLog(url: url) }
    }

    private func createVhost() {
        performAction {
            let result = await manager.createVhost(host: vhostHost, docroot: vhostDocroot.isEmpty ? nil : vhostDocroot)
            if result {
                await MainActor.run {
                    vhostHost = ""
                    vhostDocroot = ""
                }
            }
        }
    }

    private func openAdminer() {
        let urlString = "https://\(config.serverName):\(config.httpsPort)/\(config.adminerFilename)"
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    private func openWebroot() {
        NSWorkspace.shared.open(config.webroot)
    }
}

