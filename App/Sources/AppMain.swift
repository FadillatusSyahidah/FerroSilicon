import SwiftUI

@main
struct FerroSiliconApp: App {
    @StateObject private var launchdService: LaunchdService
    @StateObject private var tailService: TailService

    private let config: EnvironmentConfig?
    @State private var loadError: String?

    init() {
        do {
            let config = try EnvironmentConfigLoader().load()
            let cli = CLIService(config: config)
            let launchd = LaunchdService(config: config, cliService: cli)
            _launchdService = StateObject(wrappedValue: launchd)
            let tail = TailService(config: config, activePHPVersion: launchd.activePHPVersion)
            _tailService = StateObject(wrappedValue: tail)
            self.config = config
            _loadError = State(initialValue: nil)
        } catch {
            let placeholder = EnvironmentConfig(envURL: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ferrosilicon.env"), values: [:])
            let cli = CLIService(config: placeholder)
            let launchd = LaunchdService(config: placeholder, cliService: cli, autoRefresh: false)
            _launchdService = StateObject(wrappedValue: launchd)
            let tail = TailService(config: placeholder, activePHPVersion: placeholder.defaultPHP)
            _tailService = StateObject(wrappedValue: tail)
            self.config = nil
            _loadError = State(initialValue: "Failed to load configuration: \(error.localizedDescription)")
        }
    }

    var body: some Scene {
        WindowGroup {
            if let config {
                DashboardView(config: config)
                    .environmentObject(launchdService)
                    .environmentObject(tailService)
                    .onChange(of: launchdService.activePHPVersion) { newValue in
                        Task { await tailService.updateActivePHPVersion(newValue) }
                    }
            } else if let loadError {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 48))
                        .foregroundStyle(.orange)
                    Text(loadError)
                        .multilineTextAlignment(.center)
                        .padding()
                }
                .frame(minWidth: 480, minHeight: 320)
            } else {
                ProgressView("Loading FerroSilicon…")
                    .frame(minWidth: 480, minHeight: 320)
            }
        }
    }
}
