import Foundation
import Combine
import AppKit

@MainActor
final class TailService: ObservableObject {
    @Published var selectedTarget: LogTarget
    @Published var displayedText: String = ""

    private let config: EnvironmentConfig
    private var activePHPVersion: String
    private let maxLines = 400
    private var fileHandle: FileHandle?
    private var dispatchSource: DispatchSourceFileSystemObject?
    private let tailQueue = DispatchQueue(label: "dev.ferrosilicon.tail", qos: .utility)
    private var lineBuffer: [String] = []
    private var pendingLine: String = ""
    private var shouldSkipHistoryNextRefresh = true
    private var needsTailRestart = false

    init(config: EnvironmentConfig, activePHPVersion: String) {
        self.config = config
        self.selectedTarget = .nginxError
        self.activePHPVersion = activePHPVersion
        Task { await refresh(includeHistory: false) }
    }

    func select(_ target: LogTarget) async {
        selectedTarget = target
        await refresh()
    }

    func updateActivePHPVersion(_ version: String) async {
        activePHPVersion = version
        await refresh()
    }

    func refresh(includeHistory: Bool = true) async {
        let url = config.logURL(for: selectedTarget, activePHPVersion: activePHPVersion)
        let shouldIncludeHistory = includeHistory || !shouldSkipHistoryNextRefresh
        await openTail(at: url, includeHistory: shouldIncludeHistory)
        shouldSkipHistoryNextRefresh = false
        needsTailRestart = false
    }

    func openCurrentLog() {
        let url = config.logURL(for: selectedTarget, activePHPVersion: activePHPVersion)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    func prepareForExit() {
        stopTail()
        shouldSkipHistoryNextRefresh = true
        needsTailRestart = true
        lineBuffer.removeAll()
        pendingLine = ""
        displayedText = ""
    }

    func ensureResumed() async {
        guard needsTailRestart else { return }
        await refresh(includeHistory: false)
    }

    private func openTail(at url: URL, includeHistory: Bool) async {
        stopTail()

        guard FileManager.default.fileExists(atPath: url.path) else {
            displayedText = "Log not found at \(url.path)"
            return
        }

        do {
            let handle = try FileHandle(forReadingFrom: url)
            fileHandle = handle
            let descriptor = handle.fileDescriptor
            let localHandle = handle

            if includeHistory {
                let initialText = try loadInitialContent(using: handle)
                applyInitial(text: initialText)
            } else {
                try handle.seekToEnd()
                applyInitial(text: "")
            }

            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .extend, .rename, .delete],
                queue: tailQueue
            )

            source.setEventHandler { [weak self] in
                let events = source.data
                if events.contains(.rename) || events.contains(.delete) {
                    Task { @MainActor in
                        await self?.refresh()
                    }
                    return
                }

                let data = localHandle.readDataToEndOfFile()
                guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
                Task { @MainActor in
                    self?.appendChunk(chunk)
                }
            }

            source.setCancelHandler {
                try? localHandle.close()
            }

            source.resume()
            dispatchSource = source
        } catch {
            displayedText = "Unable to tail log: \(error.localizedDescription)"
        }
    }

    private func stopTail() {
        dispatchSource?.cancel()
        dispatchSource = nil
        if let handle = fileHandle {
            try? handle.close()
            fileHandle = nil
        }
        lineBuffer.removeAll()
        pendingLine = ""
        displayedText = ""
    }

    private func loadInitialContent(using handle: FileHandle) throws -> String {
        let fileSize = try handle.seekToEnd()
        let chunkSize: UInt64 = 64 * 1024
        let startOffset = fileSize > chunkSize ? fileSize - chunkSize : 0
        try handle.seek(toOffset: startOffset)
        let data = handle.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func applyInitial(text: String) {
        guard !text.isEmpty else {
            lineBuffer.removeAll()
            pendingLine = ""
            displayedText = ""
            return
        }

        var segments = text.components(separatedBy: "\n")
        if text.hasSuffix("\n") {
            segments.removeLast()
            pendingLine = ""
        } else {
            pendingLine = segments.popLast() ?? ""
        }

        lineBuffer = segments
        if lineBuffer.count > maxLines {
            lineBuffer = Array(lineBuffer.suffix(maxLines))
        }
        displayedText = lineBuffer.joined(separator: "\n")
    }

    private func appendChunk(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        let combined = pendingLine + chunk
        var segments = combined.components(separatedBy: "\n")

        if combined.hasSuffix("\n") {
            pendingLine = ""
        } else {
            pendingLine = segments.removeLast()
        }

        if !segments.isEmpty {
            lineBuffer.append(contentsOf: segments)
            if lineBuffer.count > maxLines {
                lineBuffer = Array(lineBuffer.suffix(maxLines))
            }
            displayedText = lineBuffer.joined(separator: "\n")
        }
    }
}
