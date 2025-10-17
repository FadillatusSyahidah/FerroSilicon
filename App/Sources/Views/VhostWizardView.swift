import SwiftUI
import UniformTypeIdentifiers

struct VhostWizardView: View {
    @EnvironmentObject private var launchdService: LaunchdService

    @State private var hostname: String = ""
    @State private var documentRoot: String = ""
    @State private var infoMessage: String?
    @State private var validationMessage: String?
    @State private var isProcessing = false
    @State private var showDocrootPicker = false

    private let domainSuffix = ".local.dev"

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            form
            actionRow
            Spacer()
        }
        .padding(32)
        .fileImporter(isPresented: $showDocrootPicker, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let url):
                if let url = url.first {
                    documentRoot = url.path
                }
            case .failure(let error):
                validationMessage = "Failed to choose directory: \(error.localizedDescription)"
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Virtual Host Wizard", systemImage: "hammer")
                .font(.largeTitle.bold())
            Text("Issue mkcert certificates and wire nginx+PHP in one action.")
                .foregroundStyle(.secondary)

            if let infoMessage {
                Label(infoMessage, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }

            if let message = validationMessage ?? launchdService.lastError {
                Label(message, systemImage: "exclamationmark.octagon.fill")
                    .foregroundStyle(.red)
            }
        }
    }

    private var form: some View {
        Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 16) {
            GridRow {
                Text("Hostname")
                    .gridColumnAlignment(.trailing)
                TextField("project\(domainSuffix)", text: $hostname)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 320)
                    .textInputAutocapitalization(.never)
            }
            GridRow {
                Text("Document Root")
                HStack {
                    TextField("~/Sites/project", text: $documentRoot)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        showDocrootPicker = true
                    } label: {
                        Label("Choose…", systemImage: "folder.badge.plus")
                    }
                }
            }
            GridRow {
                Text("")
                Text("Leave blank to default to stack_home/var/www/sites/<hostname>/public.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 16) {
            Button {
                createVhost()
            } label: {
                Label("Create Vhost", systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isHostnameValid || isProcessing)

            Button("Reset") {
                hostname = ""
                documentRoot = ""
                infoMessage = nil
                validationMessage = nil
            }
            .buttonStyle(.bordered)

            Spacer()
        }
    }

    private var isHostnameValid: Bool {
        hostname.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(domainSuffix)
    }

    private func createVhost() {
        let host = hostname
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard !host.isEmpty else {
            validationMessage = "Hostname is required."
            return
        }

        guard host.hasSuffix(domainSuffix) else {
            validationMessage = "Hostname must end with \(domainSuffix)."
            return
        }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-.")
        guard host.rangeOfCharacter(from: allowed.inverted) == nil else {
            validationMessage = "Hostname contains invalid characters."
            return
        }

        isProcessing = true
        infoMessage = nil
        validationMessage = nil

        let root = documentRoot
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let docrootArg = root.isEmpty ? nil : root

        Task {
            let success = await launchdService.createVhost(host: host, docroot: docrootArg)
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
