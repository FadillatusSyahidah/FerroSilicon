import SwiftUI

struct VhostWizardView: View {
    @EnvironmentObject private var launchdService: LaunchdService

    @State private var hostname: String = ""
    @State private var documentRoot: String = ""
    @State private var infoMessage: String?
    @State private var isProcessing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Virtual Host Wizard")
                .font(.largeTitle.bold())
            Text("Generate TLS-ready sites backed by mkcert.")
                .foregroundStyle(.secondary)

            if let infoMessage {
                Text(infoMessage)
                    .foregroundStyle(.green)
            }

            if let error = launchdService.lastError {
                Text(error)
                    .foregroundStyle(.red)
            }

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    Text("Hostname")
                        .gridColumnAlignment(.trailing)
                    TextField("project.local", text: $hostname)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 320)
                }
                GridRow {
                    Text("Document Root")
                    TextField("~/Sites/project", text: $documentRoot)
                        .textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("")
                    Text("Defaults to webroot/sites/<hostname>/public when left blank.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 16) {
                Button {
                    createVhost()
                } label: {
                    Label("Create Vhost", systemImage: "wand.and.stars")
                }
                .buttonStyle(.borderedProminent)
                .disabled(hostname.trimmingCharacters(in: .whitespaces).isEmpty || isProcessing)

                Button("Reset") {
                    hostname = ""
                    documentRoot = ""
                    infoMessage = nil
                }
                .buttonStyle(.bordered)

                Spacer()
            }

            Spacer()
        }
        .padding(32)
    }

    private func createVhost() {
        let host = hostname.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = documentRoot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }

        isProcessing = true
        infoMessage = nil

        Task {
            let success = await launchdService.createVhost(host: host, docroot: root.isEmpty ? nil : root)
            await MainActor.run {
                if success {
                    infoMessage = "Virtual host \(host) ready."
                    hostname = ""
                    documentRoot = ""
                }
                isProcessing = false
            }
        }
    }
}
