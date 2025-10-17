import SwiftUI

@main
struct FerroSiliconApp: App {
    private let config: FerroConfig?
    private let runner: CommandRunner?
    @State private var loadError: String?

    init() {
        do {
            let config = try FerroConfigLoader().load()
            self.config = config
            self.runner = CommandRunner(config: config)
        } catch {
            self.config = nil
            self.runner = nil
            _loadError = State(initialValue: "Failed to load configuration: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            if let config, let runner {
                ContentView(config: config, runner: runner)
            } else if let loadError {
                Text(loadError)
                    .foregroundStyle(.red)
                    .padding()
            } else {
                Text("Unknown startup error.")
            }
        }
    }
}

