#if os(macOS)
import Foundation
import Testing
@testable import NisabCore

@Suite struct CodexBarLocatorTests {
    private func makeFile(named name: String, in directory: URL, permissions: Int) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: name)
        try Data("#!/bin/sh\necho ok\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: file.path(percentEncoded: false))
        return file
    }

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "NisabLocator-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    @Test func defaultOrder() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        let root = home.hasSuffix("/") ? String(home.dropLast()) : home

        #expect(CodexBarLocator.defaultCandidates.map { $0.path(percentEncoded: false) } == [
            "/Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
            "\(root)/Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
            "/opt/homebrew/bin/codexbar",
            "/usr/local/bin/codexbar",
        ])
    }

    @Test func firstExecutableWins() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try makeFile(named: "first", in: directory, permissions: 0o755)
        let second = try makeFile(named: "second", in: directory, permissions: 0o755)

        #expect(CodexBarLocator(candidates: [first, second]).locate() == first)
    }

    @Test func skipsNonExecutableFile() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let plain = try makeFile(named: "plain", in: directory, permissions: 0o644)
        let tool = try makeFile(named: "tool", in: directory, permissions: 0o755)

        #expect(CodexBarLocator(candidates: [plain, tool]).locate() == tool)
    }

    @Test func skipsDirectory() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tool = try makeFile(named: "tool", in: directory, permissions: 0o755)

        #expect(CodexBarLocator(candidates: [directory, tool]).locate() == tool)
    }

    @Test func nilWhenNothingFound() {
        #expect(CodexBarLocator(candidates: [URL(filePath: "/nope/codexbar")]).locate() == nil)
    }

    @Test func runnerLocatesOnEveryRun() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let locator = CodexBarLocator(candidates: [directory.appending(path: "codexbar")])
        let runner = CLIRunner(locate: { locator.locate() })

        await #expect(throws: CLIRunnerError.notFound("CodexBar")) {
            try await runner.run(arguments: [], timeout: 600)
        }
        _ = try makeFile(named: "codexbar", in: directory, permissions: 0o755)
        let output = try await runner.run(arguments: [], timeout: 600)

        #expect(String(bytes: output.stdout, encoding: .utf8) == "ok\n")
    }

    @Test func missingCodexBarPublishesPlainHeartbeat() async throws {
        let store = AssetCapturingStore()
        let runner = CLIRunner(locate: { nil })
        let engine = SyncEngine(cli: runner, store: store, config: SyncEngineConfig(macName: "Mac", helperVersion: "1", cliVersion: "1"))

        let outcome = await engine.runCycle()

        #expect(outcome == .failed(CycleFailure(kind: .notFound, message: HelperError.codexBarMissing.wireText)))
        #expect(store.records["heartbeat"]?["lastError"] as? String == HelperError.codexBarMissing.wireText)
    }

    @Test func missingCodexBarFailsCostPlainly() async {
        let engine = CostSyncEngine(cli: CLIRunner(locate: { nil }), store: AssetCapturingStore())

        #expect(await engine.runCycle() == .failed(CycleFailure(kind: .notFound, message: HelperError.codexBarMissing.wireText)))
    }
}
#endif
