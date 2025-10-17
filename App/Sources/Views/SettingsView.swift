import SwiftUI

struct SettingsView: View {
    let config: EnvironmentConfig

    var body: some View {
        Form {
            Section(header: Text("Paths")) {
                settingsRow(label: "Stack Home", value: config.stackHome.path)
                settingsRow(label: "Runtime", value: config.runtimeDir.path)
                settingsRow(label: "Config", value: config.configDir.path)
                settingsRow(label: "Logs", value: config.logDir.path)
                settingsRow(label: "Webroot", value: config.webroot.path)
                settingsRow(label: "State", value: config.stateDir.path)
                settingsRow(label: "ferroctl", value: config.ferroctlPath.path)
            }

            Section(header: Text("Networking")) {
                settingsRow(label: "Server", value: config.serverName)
                settingsRow(label: "HTTP Port", value: config.httpPort)
                settingsRow(label: "HTTPS Port", value: config.httpsPort)
            }

            Section(header: Text("PHP")) {
                settingsRow(label: "Available", value: config.availablePHP.joined(separator: ", "))
                settingsRow(label: "Default", value: config.defaultPHP)
            }

            Section(header: Text("Launchd")) {
                settingsRow(label: "Domain", value: config.launchdDomain)
            }
        }
        .padding(24)
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
