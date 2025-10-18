import SwiftUI

struct LogsView: View {
    @EnvironmentObject private var launchdService: LaunchdService
    @EnvironmentObject private var tailService: TailService

    @State private var isRefreshing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            logViewer
        }
        .padding(32)
        .task {
            await tailService.updateActivePHPVersion(launchdService.activePHPVersion)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Live Logs", systemImage: "terminal")
                .font(.largeTitle.bold())
            Text("Follow stack activity in real time. Tail refreshes automatically every time the files update.")
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                Picker("Log Target", selection: Binding(
                    get: { tailService.selectedTarget },
                    set: { newValue in
                        Task { await tailService.select(newValue) }
                    }
                )) {
                    ForEach(LogTarget.allCases) { target in
                        Label(target.rawValue, systemImage: target.iconName)
                            .tag(target)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)

                Button {
                    Task {
                        await MainActor.run { isRefreshing = true }
                        await tailService.refresh()
                        await MainActor.run { isRefreshing = false }
                    }
                } label: {
                    Label("Manual Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(isRefreshing)

                Button {
                    tailService.openCurrentLog()
                } label: {
                    Label("Open Log", systemImage: "doc.text.magnifyingglass")
                }
                if isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
    }

    private var logViewer: some View {
        ScrollView {
            Text(tailService.displayedText.isEmpty ? "No log output yet." : tailService.displayedText)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Color.black.opacity(0.08))
                .cornerRadius(14)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.gray.opacity(0.2))
        )
    }
}
