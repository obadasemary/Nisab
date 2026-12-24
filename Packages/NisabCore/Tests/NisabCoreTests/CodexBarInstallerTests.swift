#if os(macOS)
import CryptoKit
import Foundation
import NisabCore
import Synchronization
import Testing

@Suite struct CodexBarInstallerTests {
    @Test func installsIntoFirstWritableFolder() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let progress = Mutex<[Double]>([])
        let app = try await fixture.installer().install { value in progress.withLock { $0.append(value) } }

        #expect(app == fixture.first.appending(path: "CodexBar.app"))
        #expect(try Data(contentsOf: app.appending(path: "Contents/Helpers/CodexBarCLI")) == Fixture.toolContents)
        #expect(try fixture.entries(in: fixture.first) == ["CodexBar.app"])
        #expect(try fixture.entries(in: fixture.second).isEmpty)
        #expect(progress.withLock { $0 } == [0, 0.5, 1])
    }

    @Test(arguments: [false, true]) func fallsBackToSecondFolder(blockedByFile: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try FileManager.default.removeItem(at: fixture.first)
        if blockedByFile { try Data().write(to: fixture.first) }

        let app = try await fixture.installer().install { _ in }

        #expect(app == fixture.second.appending(path: "CodexBar.app"))
        if blockedByFile {
            #expect(try Data(contentsOf: fixture.first).isEmpty)
        } else {
            #expect(!FileManager.default.fileExists(atPath: fixture.first.path(percentEncoded: false)))
        }
    }

    @Test func existingCodexBarIsLeftAlone() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = fixture.source()
        let existing = try fixture.placeExistingApp(in: fixture.second)

        await #expect(throws: InstallError.alreadyInstalled) {
            try await fixture.installer(source: source).install { _ in }
        }

        #expect(await source.downloadCount == 0)
        #expect(try Data(contentsOf: existing) == Fixture.existingContents)
        #expect(try fixture.entries(in: fixture.first).isEmpty)
    }

    @Test func appAppearingDuringDownloadIsLeftUntouched() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = fixture.source { _ in
            _ = try fixture.placeExistingApp(in: fixture.first, executable: false)
        }

        await #expect(throws: InstallError.alreadyInstalled) {
            try await fixture.installer(source: source).install { _ in }
        }

        #expect(try Data(contentsOf: fixture.tool(in: fixture.first)) == Fixture.existingContents)
        #expect(try fixture.entries(in: fixture.first) == ["CodexBar.app"])
        #expect(try fixture.entries(in: fixture.second).isEmpty)
        #expect(try fixture.entries(in: fixture.downloads).isEmpty)
    }

    @Test func wrongDigestInstallsNothing() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }

        await #expect(throws: InstallError.notVerified) {
            try await fixture.installer(source: fixture.source(digest: String(repeating: "0", count: 64))).install { _ in }
        }

        #expect(try fixture.entries(in: fixture.first).isEmpty)
        #expect(try fixture.entries(in: fixture.second).isEmpty)
    }

    @Test func badSignatureInstallsNothing() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let signature = FakeSignatureCheck { _ in
            #expect(try fixture.entries(in: fixture.first).isEmpty)
            #expect(try fixture.entries(in: fixture.second).isEmpty)
            throw InstallError.notVerified
        }

        await #expect(throws: InstallError.notVerified) {
            try await fixture.installer(signature: signature).install { _ in }
        }

        #expect(try fixture.entries(in: fixture.first).isEmpty)
        #expect(try fixture.entries(in: fixture.second).isEmpty)
    }

    @Test func secondInstallWhileRunningIsRefused() async throws {
        let starts = AsyncStream<Void>.makeStream()
        let finishes = AsyncStream<Void>.makeStream()
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = fixture.source { attempt in
            if attempt == 1 {
                starts.continuation.yield(())
                for await _ in finishes.stream { break }
            }
        }
        let installer = fixture.installer(source: source)
        let first = Task { try await installer.install { _ in } }
        for await _ in starts.stream { break }

        await #expect(throws: InstallError.alreadyRunning) {
            try await installer.install { _ in }
        }

        finishes.continuation.finish()
        _ = try await first.value
        #expect(await source.downloadCount == 1)
    }

    @Test func failedDownloadCanRetry() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let source = fixture.source { attempt in
            if attempt == 1 { throw InstallError.offline }
        }
        let installer = fixture.installer(source: source)

        await #expect(throws: InstallError.offline) {
            try await installer.install { _ in }
        }

        #expect(try await installer.install { _ in } == fixture.first.appending(path: "CodexBar.app"))
        #expect(await source.downloadCount == 2)
    }

    @Test(arguments: [false, true]) func temporaryFilesAreRemoved(rejectSignature: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let extracted = Mutex<URL?>(nil)
        let signature = FakeSignatureCheck { app in
            extracted.withLock { $0 = app }
            if rejectSignature { throw InstallError.notVerified }
        }

        let installer = fixture.installer(signature: signature)
        if rejectSignature {
            await #expect(throws: InstallError.notVerified) { try await installer.install { _ in } }
        } else {
            _ = try await installer.install { _ in }
        }

        let app = try #require(extracted.withLock { $0 })
        #expect(!FileManager.default.fileExists(atPath: app.deletingLastPathComponent().path(percentEncoded: false)))
        #expect(try fixture.entries(in: fixture.downloads).isEmpty)
    }

    @Test func cancelledInstallRemovesDownloadAndCanRetry() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let starts = AsyncStream<Void>.makeStream()
        let finishes = AsyncStream<Void>.makeStream()
        let source = fixture.source { attempt in
            if attempt == 1 {
                starts.continuation.yield(())
                for await _ in finishes.stream { break }
            }
        }
        let installer = fixture.installer(source: source)
        let first = Task { try await installer.install { _ in } }
        for await _ in starts.stream { break }

        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }

        #expect(try fixture.entries(in: fixture.downloads).isEmpty)
        #expect(try fixture.entries(in: fixture.first).isEmpty)
        #expect(try await installer.install { _ in } == fixture.first.appending(path: "CodexBar.app"))
    }

    private struct Fixture {
        static let toolContents = Data("fake CodexBar CLI".utf8)
        static let existingContents = Data("previous install".utf8)

        let root: URL
        let first: URL
        let second: URL
        let downloads: URL
        let archive: URL
        let digest: String

        init() throws {
            let files = FileManager.default
            root = files.temporaryDirectory.appending(path: "NisabInstallTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            first = root.appending(path: "first", directoryHint: .isDirectory)
            second = root.appending(path: "second", directoryHint: .isDirectory)
            downloads = root.appending(path: "downloads", directoryHint: .isDirectory)
            archive = root.appending(path: "fixture.zip")
            let app = root.appending(path: "fixture/CodexBar.app", directoryHint: .isDirectory)
            do {
                for folder in [first, second, downloads] {
                    try files.createDirectory(at: folder, withIntermediateDirectories: true)
                }
                let cli = app.appending(path: "Contents/Helpers/CodexBarCLI")
                try files.createDirectory(at: cli.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Self.toolContents.write(to: cli)
                let process = Process()
                process.executableURL = URL(filePath: "/usr/bin/ditto")
                process.arguments = ["-c", "-k", "--keepParent", app.path(percentEncoded: false), archive.path(percentEncoded: false)]
                try process.run()
                process.waitUntilExit()
                try #require(process.terminationStatus == 0)
                digest = SHA256.hash(data: try Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
            } catch {
                try? files.removeItem(at: root)
                throw error
            }
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
        }

        func tool(in destination: URL) -> URL {
            destination.appending(path: "CodexBar.app/Contents/Helpers/CodexBarCLI")
        }

        func placeExistingApp(in destination: URL, executable: Bool = true) throws -> URL {
            let cli = tool(in: destination)
            try FileManager.default.createDirectory(at: cli.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.existingContents.write(to: cli)
            try FileManager.default.setAttributes([.posixPermissions: executable ? 0o755 : 0o644], ofItemAtPath: cli.path(percentEncoded: false))
            return cli
        }

        func entries(in folder: URL) throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        }

        func source(digest: String? = nil, onDownload: @escaping @Sendable (Int) async throws -> Void = { _ in }) -> FakeSource {
            let release = CodexBarRelease(
                version: "0.87.0",
                downloadURL: URL(string: "https://github.com/steipete/CodexBar/releases/download/v0.87.0/fixture.zip")!,
                sha256: digest ?? self.digest
            )
            return FakeSource(release: release, archive: archive, downloads: downloads, onDownload: onDownload)
        }

        func installer(source: FakeSource? = nil, signature: FakeSignatureCheck = FakeSignatureCheck { _ in }) -> CodexBarInstaller {
            CodexBarInstaller(
                source: source ?? self.source(),
                signature: signature,
                locator: CodexBarLocator(candidates: [tool(in: first), tool(in: second)]),
                destinations: [first, second]
            )
        }
    }

    private actor FakeSource: ReleaseSource {
        let release: CodexBarRelease
        let archive: URL
        let downloads: URL
        let onDownload: @Sendable (Int) async throws -> Void
        private(set) var downloadCount = 0

        init(release: CodexBarRelease, archive: URL, downloads: URL, onDownload: @escaping @Sendable (Int) async throws -> Void) {
            self.release = release
            self.archive = archive
            self.downloads = downloads
            self.onDownload = onDownload
        }

        func latest() async throws -> CodexBarRelease { release }

        func download(_ release: CodexBarRelease, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
            downloadCount += 1
            let file = downloads.appending(path: "\(UUID().uuidString).zip")
            progress(0)
            try FileManager.default.copyItem(at: archive, to: file)
            do {
                progress(0.5)
                try await onDownload(downloadCount)
                progress(1)
                return file
            } catch {
                try? FileManager.default.removeItem(at: file)
                throw error
            }
        }
    }

    private struct FakeSignatureCheck: SignatureChecking {
        let verifyApp: @Sendable (URL) throws -> Void

        func verify(_ app: URL) throws {
            try verifyApp(app)
        }
    }
}
#endif
