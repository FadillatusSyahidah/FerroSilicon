import SwiftUI

struct SettingsView: View {
    let config: EnvironmentConfig

    @EnvironmentObject private var launchdService: LaunchdService

    @State private var phpSelection: String = ""
    @State private var isSwitchingPHP = false
    @State private var isRunningDiagnose = false
    @State private var diagnoseOutput: String?
    @State private var showDiagnoseSheet = false

    var body: some View {
        Form {
            phpSection
            quickActionsSection
            diagnosticsSection
            pathsSection
            networkingSection
            launchdSection
        }
        .padding(24)
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            phpSelection = launchdService.activePHPVersion
        }
        .onChange(of: launchdService.activePHPVersion) { _, newValue in
            phpSelection = newValue
        }
        .sheet(isPresented: $showDiagnoseSheet) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Diagnose Output")
                        .font(.title2.bold())
                    Spacer()
                    Button("Close") { showDiagnoseSheet = false }
                }
                ScrollView {
                    Text(diagnoseOutput ?? "No output captured.")
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(24)
            .frame(minWidth: 600, minHeight: 400)
        }
    }

    private var phpSection: some View {
        Section(header: Text("PHP Runtime")) {
            Picker("Active PHP Version", selection: $phpSelection) {
                ForEach(config.availablePHP, id: \.self) { version in
                    Text(version).tag(version)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: phpSelection) { _, newValue in
                guard newValue != launchdService.activePHPVersion else { return }
                Task {
                    await MainActor.run { isSwitchingPHP = true }
                    let success = await launchdService.switchPHP(to: newValue)
                    await MainActor.run {
                        if !success {
                            phpSelection = launchdService.activePHPVersion
                        }
                        isSwitchingPHP = false
                    }
                }
            }

            if isSwitchingPHP {
                ProgressView("Switching PHP to \(phpSelection)…")
            }
        }
    }

    private var quickActionsSection: some View {
        Section(header: Text("Quick Actions")) {
            Button {
                launchdService.openWebroot()
            } label: {
                Label("Open Webroot in Finder", systemImage: "folder")
            }

            Button {
                launchdService.openAdminer()
            } label: {
                Label("Open Adminer", systemImage: "safari")
            }
            .disabled(!config.adminerEnabled)
        }
    }

    private var diagnosticsSection: some View {
        Section(header: Text("Diagnostics")) {
            Button {
                Task {
                    await MainActor.run { isRunningDiagnose = true }
                    let output = await launchdService.runDiagnostics()
                    let error = launchdService.lastError
                    await MainActor.run {
                        isRunningDiagnose = false
                        diagnoseOutput = output ?? error ?? "No output captured."
                        showDiagnoseSheet = true
                    }
                }
            } label: {
                Label("Run Diagnose Script", systemImage: "stethoscope")
            }
            .disabled(isRunningDiagnose)

            if isRunningDiagnose {
                ProgressView("Running scripts/diagnose.sh…")
            }
        }
    }

    private var pathsSection: some View {
        Section(header: Text("Stack Paths")) {
            settingsRow(label: "Stack Home", value: config.stackHome.path)
            settingsRow(label: "Runtime", value: config.runtimeDir.path)
            settingsRow(label: "Config", value: config.configDir.path)
            settingsRow(label: "Logs", value: config.logDir.path)
            settingsRow(label: "Webroot", value: config.webroot.path)
            settingsRow(label: "State", value: config.stateDir.path)
            settingsRow(label: "ferroctl", value: config.ferroctlPath.path)
        }
    }

    private var networkingSection: some View {
        Section(header: Text("Networking")) {
            settingsRow(label: "Server", value: config.serverName)
            settingsRow(label: "HTTP Port", value: config.httpPort)
            settingsRow(label: "HTTPS Port", value: config.httpsPort)
        }
    }

    private var launchdSection: some View {
        Section(header: Text("Launchd Domain")) {
            settingsRow(label: "Label Prefix", value: config.launchdDomain)
        }
    }

    private func settingsRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .multilineTextAlignment(.trailing)
        }
    }
}
