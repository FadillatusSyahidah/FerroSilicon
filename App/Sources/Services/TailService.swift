import Foundation
import Combine

@MainActor
final class TailService: ObservableObject {
    @Published var selectedTarget: LogTarget
    @Published var displayedText: String = ""

    private let config: EnvironmentConfig
    private var timer: AnyCancellable?
    private var activePHPVersion: String
    private let maxLines = 400

    init(config: EnvironmentConfig, activePHPVersion: String) {
        self.config = config
        self.selectedTarget = .nginxError
        self.activePHPVersion = activePHPVersion
        startTimer()
        Task { await refresh() }
    }

    deinit {
        timer?.cancel()
    }

    func select(_ target: LogTarget) async {
        selectedTarget = target
        await refresh()
    }

    func updateActivePHPVersion(_ version: String) async {
        activePHPVersion = version
        await refresh()
    }

    func refresh() async {
        let url = config.logURL(for: selectedTarget, activePHPVersion: activePHPVersion)
        do {
            let contents = try String(contentsOf: url, encoding: .utf8)
            let lines = contents.split(whereSeparator: \.isNewline)
            let tail = lines.suffix(maxLines)
            displayedText = tail.joined(separator: "\n")
        } catch {
            displayedText = "Unable to read log: \(error.localizedDescription)"
        }
    }

    private func startTimer() {
        timer = Timer.publish(every: 2.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { await self?.refresh() }
            }
    }
}
