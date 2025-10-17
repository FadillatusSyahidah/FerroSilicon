import Foundation

@MainActor
final class CLIService: ObservableObject {
    let config: EnvironmentConfig

    init(config: EnvironmentConfig) {
        self.config = config
    }

    func run(_ arguments: [String]) async throws -> CommandResult {
        try await runFerroctl(arguments)
    }

    func runFerroctl(_ arguments: [String]) async throws -> CommandResult {
        try await execute(
            executable: config.ferroctlPath.path,
            arguments: arguments,
            workingDirectory: config.projectRoot.path
        )
    }

    func runDiagnose() async throws -> CommandResult {
        let diagnoseScript = config.projectRoot.appendingPathComponent("scripts/diagnose.sh")
        return try await execute(
            executable: diagnoseScript.path,
            arguments: [],
            workingDirectory: config.projectRoot.path
        )
    }

    private func execute(executable: String, arguments: [String], workingDirectory: String) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.currentDirectoryPath = workingDirectory

            var environment = ProcessInfo.processInfo.environment
            environment["STACK_ENV_PATH"] = config.envURL.path
            environment["STACK_PROJECT_ROOT"] = config.projectRoot.path
            process.environment = environment

            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            var stdoutData = Data()
            var stderrData = Data()

            stdout.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if !chunk.isEmpty {
                    stdoutData.append(chunk)
                }
            }

            stderr.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if !chunk.isEmpty {
                    stderrData.append(chunk)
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
                    continuation.resume(throwing: CommandExecutionError.processFailure(exitCode: proc.terminationStatus, output: output + errorOutput))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: CommandExecutionError.runtime("Failed to launch ferroctl: \(error.localizedDescription)"))
            }
        }
    }
}
