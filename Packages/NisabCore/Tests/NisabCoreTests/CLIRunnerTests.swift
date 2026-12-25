#if os(macOS)
import Foundation
import Testing
@testable import NisabCore

@Test func echoReturnsStdout() async throws {
    let output = try await CLIRunner(executable: URL(filePath: "/bin/echo")).run(arguments: ["hi"], timeout: 600)
    #expect(String(bytes: output.stdout, encoding: .utf8) == "hi\n")
    #expect(output.exitCode == 0)
    #expect(output.stderr.isEmpty)
}

@Test func sleepTimesOut() async {
    await #expect(throws: CLIRunnerError.timedOut) {
        try await CLIRunner(executable: URL(filePath: "/bin/sleep")).run(arguments: ["600"], timeout: 0.5)
    }
}

@Test func largeOutputIsReturnedInFull() async throws {
    let output = try await CLIRunner(executable: URL(filePath: "/bin/sh"))
        .run(arguments: ["-c", "head -c 300000 /dev/zero | tr '\\0' a"], timeout: 600)
    #expect(output.stdout.count == 300_000)
}

@Test func nonZeroExitReturnsStdoutStderrAndCode() async throws {
    let output = try await CLIRunner(executable: URL(filePath: "/bin/sh"))
        .run(arguments: ["-c", "echo '[]'; echo 'cookie expired' >&2; exit 3"], timeout: 600)
    #expect(String(bytes: output.stdout, encoding: .utf8) == "[]\n")
    #expect(output.stderr == "cookie expired")
    #expect(output.exitCode == 3)
}

@Test func falseExitsWithOneAndEmptyOutput() async throws {
    let output = try await CLIRunner(executable: URL(filePath: "/usr/bin/false")).run(arguments: [], timeout: 600)
    #expect(output == CLIOutput(stdout: Data(), stderr: "", exitCode: 1))
}

@Test func missingExecutableThrows() async {
    await #expect(throws: CLIRunnerError.notFound("/nope")) {
        try await CLIRunner(executable: URL(filePath: "/nope")).run(arguments: [], timeout: 600)
    }
}
#endif
