import SwiftUI

struct DashboardView: View {
    let config: EnvironmentConfig

    @EnvironmentObject private var launchdService: LaunchdService

    @State private var isPerformingAction = false

    private let serviceOrder: [ServiceType] = [.php, .mariadb, .nginx]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                header
                serviceGrid
                statusFooter
            }
            .padding(32)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("FerroSilicon Dashboard", systemImage: "server.rack")
                .font(.system(size: 32, weight: .semibold, design: .rounded))
            Text("Monitor and orchestrate the local Apple Silicon stack.")
                .foregroundStyle(.secondary)

            if let message = launchdService.lastMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }

            if let error = launchdService.lastError {
                Label(error, systemImage: "exclamationmark.octagon.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    private var serviceGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 20), count: 3)

        return LazyVGrid(columns: columns, spacing: 20) {
            ForEach(serviceOrder, id: \.self) { service in
                serviceCard(for: service)
            }
        }
    }

    private func serviceCard(for service: ServiceType) -> some View {
        let status = launchdService.statuses[service]
        let icon = iconName(for: service)
        let accent = color(for: status?.state)
        let state = status?.state
        let isRunning = state == .running
        let isStopped = state == .stopped

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(service.displayName, systemImage: icon)
                    .font(.title2.weight(.semibold))
                Spacer()
                statusBadge(for: status?.state)
            }

            Text(status?.label ?? "No status available")
                .foregroundStyle(.secondary)
                .lineLimit(3)

            HStack(spacing: 12) {
                Button {
                    perform { await launchdService.start(service: service) }
                } label: {
                    Label("Start", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(isPerformingAction || isRunning)

                Button {
                    perform { await launchdService.stop(service: service) }
                } label: {
                    Label("Stop", systemImage: "pause.fill")
                }
                .buttonStyle(.bordered)
                .disabled(isPerformingAction || isStopped)

                Button {
                    perform { await launchdService.restart(service: service) }
                } label: {
                    Label("Restart", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.bordered)
                .disabled(isPerformingAction || state == .restarting)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.gray.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.opacity(0.35), lineWidth: 1)
        )
    }

    private var statusFooter: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Shortcuts")
                .font(.title3.bold())

            HStack(spacing: 16) {
                Button {
                    Task { await launchdService.pollStatus() }
                } label: {
                    Label("Poll Status", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)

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
            }
        }
    }

    private func iconName(for service: ServiceType) -> String {
        switch service {
        case .php:
            return "chevron.left.forwardslash.chevron.right"
        case .mariadb:
            return "internaldrive"
        case .nginx:
            return "network"
        }
    }

    private func color(for state: ServiceState?) -> Color {
        switch state {
        case .running:
            return .green
        case .stopped:
            return .red
        case .restarting:
            return .yellow
        case .unknown, .none:
            return .gray
        }
    }

    private func statusBadge(for state: ServiceState?) -> some View {
        let text: String
        let color: Color

        switch state {
        case .running:
            text = "Running"
            color = .green
        case .stopped:
            text = "Stopped"
            color = .red
        case .restarting:
            text = "Restarting"
            color = .yellow
        default:
            text = "Unknown"
            color = .gray
        }

        return HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(color.opacity(0.12))
        )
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
