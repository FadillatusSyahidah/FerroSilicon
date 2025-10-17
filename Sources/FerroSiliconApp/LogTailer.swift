import Foundation
import Combine

@MainActor
final class LogTailer: ObservableObject {
    @Published var displayedText: String = ""

    private var logURL: URL?
    private var timer: AnyCancellable?
    private let maxLines = 400

    init(initialURL: URL?) {
        self.logURL = initialURL
        startTimer()
        Task { await refresh() }
    }

    deinit {
        timer?.cancel()
    }

    func updateLog(url: URL) async {
        logURL = url
        await refresh()
    }

    func refresh() async {
        guard let url = logURL else {
            displayedText = "No log selected."
            return
        }
        do {
            let data = try String(contentsOf: url, encoding: .utf8)
            let lines = data.split(whereSeparator: \.isNewline)
            let tail = lines.suffix(maxLines)
            displayedText = tail.joined(separator: "\n")
        } catch {
            displayedText = "Unable to read log: \(error.localizedDescription)"
        }
    }

    private func startTimer() {
        timer = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                Task { await self?.refresh() }
            }
    }
}

