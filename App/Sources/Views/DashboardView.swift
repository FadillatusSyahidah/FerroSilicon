import SwiftUI

struct DashboardView: View {
    let config: EnvironmentConfig

    @EnvironmentObject private var launchdService: LaunchdService
    @EnvironmentObject private var tailService: TailService

    @State private var isPerformingAction = false

    var body: some View {
        TabView {
            overviewTab
                .tabItem { Label("Overview", systemImage: "square.grid.2x2") }
            LogsView()
                .tabItem { Label("Logs", systemImage: "text.justify") }
            VhostWizardView()
                .tabItem { Label("Vhosts", systemImage: "wand.and.stars") }
            SettingsView(config: config)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .frame(minWidth: 900, minHeight: 720)
    }

    private var overviewTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                serviceCards
                phpSwitcher
                quickActions
            }
            .padding(32)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("FerroSilicon")
                .font(.largeTitle.bold())
            Text("Native Apple Silicon stack controller")
                .foregroundStyle(.secondary)
            if let message = launchdService.lastMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.subheadline)
            }
            if let error = launchdService.lastError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }
        }
    }

    private var serviceCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Services")
                .font(.title2.bold())
            ForEach(ServiceType.allCases) { service in
                HStack(spacing: 16) {
                    statusIndicator(for: service)
                    Spacer()
                    Button("Start") {
                        perform { await launchdService.start(service: service) }
                    }
                    .disabled(isPerformingAction)
                    Button("Stop") {
                        perform { await launchdService.stop(service: service) }
                    }
                    .disabled(isPerformingAction)
                    Button("Restart") {
                        perform { await launchdService.restart(service: service) }
                    }
                    .disabled(isPerformingAction)
                }
                Divider()
            }
        }
    }

    private var phpSwitcher: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PHP Version")
                .font(.title2.bold())
            Picker("Active PHP", selection: Binding(
                get: { launchdService.activePHPVersion },
                set: { newValue in
                    perform { await launchdService.switchPHP(to: newValue) }
                }
            )) {
                ForEach(config.availablePHP, id: \.self) { version in
                    Text(version).tag(version)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Actions")
                .font(.title2.bold())
            HStack(spacing: 16) {
                Button {
                    launchdService.openWebroot()
                } label: {
                    Label("Open Webroot", systemImage: "folder")
                }
                .buttonStyle(.bordered)

                Button {
                    launchdService.openAdminer()
                } label: {
                    Label("Open Adminer", systemImage: "network")
                }
                .buttonStyle(.bordered)
                .disabled(!config.adminerEnabled)

                Button {
                    perform {
                        await launchdService.refreshStatus()
                        await tailService.refresh()
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func statusIndicator(for service: ServiceType) -> some View {
        let status = launchdService.statuses[service]
        let color: Color
        switch status?.state {
        case .running:
            color = .green
        case .stopped:
            color = .orange
        default:
            color = .gray
        }

        return HStack(spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(service.displayName)
                    .font(.headline)
                Text(status?.label ?? "Unknown state")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
        }
    }

    private func perform(_ operation: @escaping () async -> Void) {
        isPerformingAction = true
        Task {
            await operation()
            await MainActor.run {
                isPerformingAction = false
            }
        }
    }
}
