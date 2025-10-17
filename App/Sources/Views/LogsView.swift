import SwiftUI

struct LogsView: View {
    @EnvironmentObject private var launchdService: LaunchdService
    @EnvironmentObject private var tailService: TailService

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Logs")
                    .font(.largeTitle.bold())
                Spacer()
                Picker("Log", selection: Binding(
                    get: { tailService.selectedTarget },
                    set: { newValue in
                        Task { await tailService.select(newValue) }
                    }
                )) {
                    ForEach(LogTarget.allCases) { target in
                        Label(target.rawValue, systemImage: target.iconName).tag(target)
                    }
                }
                .pickerStyle(.menu)

                Button {
                    Task { await tailService.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }

            ScrollView {
                Text(tailService.displayedText)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.thinMaterial)
                    .cornerRadius(12)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(32)
        .task {
            await tailService.updateActivePHPVersion(launchdService.activePHPVersion)
        }
    }
}
