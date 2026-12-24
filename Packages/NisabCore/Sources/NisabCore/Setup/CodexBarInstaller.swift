#if os(macOS)
import CryptoKit
import Darwin
import Foundation
import Synchronization

public enum InstallError: Error, Equatable, Sendable {
    case alreadyInstalled, alreadyRunning, offline, releaseUnreadable, notVerified, couldNotCopy

    public var message: String {
        switch self {
        case .alreadyInstalled: "CodexBar is already installed"
        case .alreadyRunning: "CodexBar is already being installed"
        case .offline: "Check your internet connection and try again"
        case .releaseUnreadable: "CodexBar's download page could not be read. Try again later"
        case .notVerified: "The download could not be verified, so nothing was installed"
        case .couldNotCopy: "Nisab could not save CodexBar in Applications"
        }
    }
}

public actor CodexBarInstaller {
    private static let appName = "CodexBar.app"
    private static let userApplications = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory)

    private let source: any ReleaseSource
    private let signature: any SignatureChecking
    private let locator: CodexBarLocator
    private let destinations: [URL]
    private var isInstalling = false

    public init(
        source: any ReleaseSource = GitHubReleaseSource(),
        signature: any SignatureChecking = CodexBarSignatureCheck(),
        locator: CodexBarLocator = CodexBarLocator(),
        destinations: [URL] = [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications", directoryHint: .isDirectory),
        ]
    ) {
        self.source = source
        self.signature = signature
        self.locator = locator
        self.destinations = destinations
    }

    public func install(progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard !isInstalling else { throw InstallError.alreadyRunning }
        isInstalling = true
        defer { isInstalling = false }

        try requireAbsentCodexBar()
        try Task.checkCancellation()
        let release = try await source.latest()
        try Task.checkCancellation()

        let archive = try await source.download(release, progress: progress)
        defer { try? FileManager.default.removeItem(at: archive) }
        try Task.checkCancellation()
        try Self.verifyDigest(of: archive, expected: release.sha256)

        let scratch = FileManager.default.temporaryDirectory.appending(path: "NisabCodexBar-\(UUID().uuidString)", directoryHint: .isDirectory)
        try Self.createPrivateDirectory(scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let app = try await verifiedApp(from: archive, in: scratch)
        return try installVerifiedApp(app)
    }

    public func hasExistingInstallation() -> Bool {
        if locator.locate() != nil { return true }
        return destinations.contains { destination in
            var info = stat()
            let path = destination.appending(path: Self.appName).path(percentEncoded: false)
            return lstat(path, &info) == 0
        }
    }

    private func requireAbsentCodexBar() throws {
        guard !hasExistingInstallation() else { throw InstallError.alreadyInstalled }
    }

    private static func verifyDigest(of archive: URL, expected: String) throws {
        do {
            let file = try FileHandle(forReadingFrom: archive)
            defer { try? file.close() }
            var sha256 = SHA256()
            while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty {
                try Task.checkCancellation()
                sha256.update(data: chunk)
            }
            let actual = sha256.finalize().map { String(format: "%02x", $0) }.joined()
            guard actual == expected.lowercased() else { throw InstallError.notVerified }
        } catch {
            try Task.checkCancellation()
            throw InstallError.notVerified
        }
    }

    private func verifiedApp(from archive: URL, in scratch: URL) async throws -> URL {
        do {
            try await Self.unzip(archive, into: scratch)
            try Task.checkCancellation()
            let app = scratch.appending(path: Self.appName, directoryHint: .isDirectory)
            let values = try app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink == false else { throw InstallError.notVerified }
            try signature.verify(app)
            return app
        } catch {
            try Task.checkCancellation()
            throw InstallError.notVerified
        }
    }

    private static func unzip(_ archive: URL, into scratch: URL) async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path(percentEncoded: false), scratch.path(percentEncoded: false)]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let launch = Mutex(())

        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    try launch.withLock { _ in
                        try Task.checkCancellation()
                        try process.run()
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            launch.withLock { _ in
                if process.isRunning { process.terminate() }
            }
        }
        guard status == 0 else { throw InstallError.notVerified }
    }

    private func installVerifiedApp(_ app: URL) throws -> URL {
        let files = FileManager.default
        for destination in destinations {
            try Task.checkCancellation()
            try requireAbsentCodexBar()
            do {
                if destination.standardizedFileURL.path(percentEncoded: false) == Self.userApplications.path(percentEncoded: false) {
                    try files.createDirectory(at: destination, withIntermediateDirectories: true)
                }
                let staging = destination.appending(path: ".NisabCodexBar-\(UUID().uuidString)", directoryHint: .isDirectory)
                try Self.createPrivateDirectory(staging)
                defer { try? files.removeItem(at: staging) }

                let stagedApp = staging.appending(path: Self.appName, directoryHint: .isDirectory)
                try files.copyItem(at: app, to: stagedApp)
                try Task.checkCancellation()
                try requireAbsentCodexBar()

                let installedApp = destination.appending(path: Self.appName)
                try Self.renameExclusively(stagedApp, to: installedApp)
                return installedApp
            } catch InstallError.alreadyInstalled {
                throw InstallError.alreadyInstalled
            } catch {
                try Task.checkCancellation()
            }
        }
        throw InstallError.couldNotCopy
    }

    private static func renameExclusively(_ app: URL, to destination: URL) throws {
        let result = renamex_np(app.path(percentEncoded: false), destination.path(percentEncoded: false), UInt32(RENAME_EXCL))
        if result == 0 { return }
        if errno == EEXIST || errno == ENOTEMPTY { throw InstallError.alreadyInstalled }
        throw InstallError.couldNotCopy
    }

    private static func createPrivateDirectory(_ directory: URL) throws {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch {
            throw InstallError.couldNotCopy
        }
    }
}
#endif
