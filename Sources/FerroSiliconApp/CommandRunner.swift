import Foundation

struct CommandResult {
    let output: String
    let error: String
    let exitStatus: Int32
}

struct CommandError: Error {
    let exitCode: Int32
    let output: String
}

final class CommandRunner {
    private let config: FerroConfig

    init(config: FerroConfig) {
        self.config = config
    }

    func runFerrocTl(_ arguments: [String]) async throws -> CommandResult {
        try await run(executable: config.ferroctlPath.path, arguments: arguments, workingDirectory: config.baseDir.path)
    }

    private func run(executable: String, arguments: [String], workingDirectory: String? = nil) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.environment = ProcessInfo.processInfo.environment
            if let cwd = workingDirectory {
                process.currentDirectoryPath = cwd
            }

            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            var stdoutData = Data()
            var stderrData = Data()

            stdout.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    stdoutData.append(data)
                }
            }

            stderr.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if !data.isEmpty {
                    stderrData.append(data)
                }
            }

            process.terminationHandler = { proc in
                stdout.fileHandleForReading.readabilityHandler = nil
                stderr.fileHandleForReading.readabilityHandler = nil
                stdoutData.append(stdout.fileHandleForReading.readDataToEndOfFile())
                stderrData.append(stderr.fileHandleForReading.readDataToEndOfFile())
                let output = String(data: stdoutData, encoding: .utf8) ?? ""
                let errorOutput = String(data: stderrData, encoding: .utf8) ?? ""
                if proc.terminationStatus == 0 {
                    continuation.resume(returning: CommandResult(output: output, error: errorOutput, exitStatus: proc.terminationStatus))
                } else {
                    continuation.resume(throwing: CommandError(exitCode: proc.terminationStatus, output: output + errorOutput))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
