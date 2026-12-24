#if os(macOS)
import Foundation
import Synchronization

public struct CLIOutput: Sendable, Equatable {
    public let stdout: Data
    public let stderr: String
    public let exitCode: Int32

    public init(stdout: Data, stderr: String = "", exitCode: Int32 = 0) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}

public protocol CLIRunning: Sendable {
    func run(arguments: [String], timeout: TimeInterval) async throws -> CLIOutput
}

public enum CLIRunnerError: Error, Equatable {
    case timedOut
    case notFound(String)
}

public actor CLIRunner: CLIRunning {
    private static let killGracePeriod: Duration = .seconds(2)

    private let locate: @Sendable () -> URL?

    public init(executable: URL) {
        locate = { executable }
    }

    public init(locate: @escaping @Sendable () -> URL?) {
        self.locate = locate
    }

    public func run(arguments: [String], timeout: TimeInterval) async throws -> CLIOutput {
        guard let executable = locate() else {
            throw CLIRunnerError.notFound("CodexBar")
        }
        let path = executable.path(percentEncoded: false)
        guard FileManager.default.isExecutableFile(atPath: path) else {
            throw CLIRunnerError.notFound(path)
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let outputReader = Task { await Self.readToEnd(stdout.fileHandleForReading) }
        let errorReader = Task { await Self.readToEnd(stderr.fileHandleForReading) }

        let didTimeOut = Mutex(false)
        let watchdog = Task {
            try await Task.sleep(for: .seconds(timeout))
            didTimeOut.withLock { $0 = true }
            process.terminate()
            try await Task.sleep(for: Self.killGracePeriod)
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }

        let status: Int32
        do {
            status = try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } catch {
            watchdog.cancel()
            try? stdout.fileHandleForWriting.close()
            try? stderr.fileHandleForWriting.close()
            throw error
        }
        watchdog.cancel()

        let output = await outputReader.value
        let errorOutput = await errorReader.value

        if didTimeOut.withLock({ $0 }) {
            throw CLIRunnerError.timedOut
        }
        let message = (String(bytes: errorOutput, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return CLIOutput(stdout: output, stderr: message, exitCode: status)
    }

    private static func readToEnd(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }
}
#endif
