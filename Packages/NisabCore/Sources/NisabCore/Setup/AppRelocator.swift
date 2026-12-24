#if os(macOS)
import Darwin
import Foundation

public enum AppRelocationError: Error, Equatable {
    case occupied, appStillRunning, couldNotMove, couldNotRestore
}

public struct RelocationEntry: Equatable, Sendable {
    let device: UInt64
    let inode: UInt64
    let bundleIdentifier: String?
}

public protocol RelocationFiles: Sendable {
    func createFolder(_ url: URL, privateFolder: Bool) throws
    func entry(at url: URL) throws -> RelocationEntry?
    func copy(_ source: URL, to destination: URL) throws
    func move(_ source: URL, to destination: URL) throws
    func remove(_ url: URL) throws
    func trash(_ url: URL) throws
}

public enum RelocationQuit: Sendable {
    case notRunning, quit, stillRunning
}

public protocol RelocationApplications: Sendable {
    func quitApp(at url: URL) async throws -> RelocationQuit
    func isRunning(at url: URL) async -> Bool
    func openApp(at url: URL) async throws
}

public actor AppRelocator {
    private let systemApplications: URL
    private let userApplications: URL
    private let bundleIdentifier: String
    private let files: any RelocationFiles
    private let apps: any RelocationApplications
    private var moving = false

    public init(
        systemApplications: URL, userApplications: URL, bundleIdentifier: String,
        files: any RelocationFiles = DiskRelocationFiles(), apps: any RelocationApplications
    ) {
        self.systemApplications = systemApplications
        self.userApplications = userApplications
        self.bundleIdentifier = bundleIdentifier
        self.files = files
        self.apps = apps
    }

    public nonisolated func isInstalled(_ app: URL) -> Bool {
        let parent = app.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path
        return [systemApplications, userApplications].contains { $0.resolvingSymlinksInPath().standardizedFileURL.path == parent }
    }

    @discardableResult
    public func relocate(_ source: URL) async throws -> URL {
        guard !moving, !isInstalled(source) else { throw AppRelocationError.couldNotMove }
        moving = true
        defer { moving = false }

        do {
            let staging = try prepareStaging()
            var removeStaging = true
            defer {
                if removeStaging { try? files.remove(staging) }
            }
            let target = Self.app(in: staging.deletingLastPathComponent())
            do {
                removeStaging = try await replace(source, at: target, staging: staging)
                return target
            } catch AppRelocationError.couldNotRestore {
                removeStaging = false
                throw AppRelocationError.couldNotRestore
            }
        } catch let error as AppRelocationError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AppRelocationError.couldNotMove
        }
    }

    private static func app(in folder: URL) -> URL {
        folder.appending(path: "NisabBridge.app", directoryHint: .isDirectory)
    }

    private func prepareStaging() throws -> URL {
        let name = ".NisabBridge-\(UUID().uuidString)"
        let systemStaging = systemApplications.appending(path: name, directoryHint: .isDirectory)
        do {
            try files.createFolder(systemStaging, privateFolder: true)
            return systemStaging
        } catch let error as CocoaError where [.fileWriteNoPermission, .fileWriteVolumeReadOnly].contains(error.code) {
            try files.createFolder(userApplications, privateFolder: false)
            let userStaging = userApplications.appending(path: name, directoryHint: .isDirectory)
            try files.createFolder(userStaging, privateFolder: true)
            return userStaging
        }
    }

    private func replace(_ source: URL, at target: URL, staging: URL) async throws -> Bool {
        let old = try files.entry(at: target)
        if let old, old.bundleIdentifier != bundleIdentifier { throw AppRelocationError.occupied }
        let incoming = staging.appending(path: "Incoming.app")
        try files.copy(source, to: incoming)
        guard let new = try files.entry(at: incoming), new.bundleIdentifier == bundleIdentifier else {
            throw AppRelocationError.couldNotMove
        }

        let backup = Self.app(in: staging.appending(path: "Previous", directoryHint: .isDirectory))
        var stopped: [URL] = []
        do {
            try await quitOldCopies(&stopped)
            try Task.checkCancellation()
            guard try files.entry(at: target) == old else { throw AppRelocationError.occupied }
            try swap(incoming, into: target, old: old, backup: backup)
            try await launch(target, incoming: incoming, placed: new, backup: old == nil ? nil : backup)
        } catch {
            let restoreFailed = error as? AppRelocationError == .couldNotRestore
            for app in stopped where !(restoreFailed && app == target) { try? await apps.openApp(at: app) }
            throw error
        }
        return trashOldCopies(backup: old == nil ? nil : backup, target: target)
    }

    private func quitOldCopies(_ stopped: inout [URL]) async throws {
        for app in [systemApplications, userApplications].map(Self.app) {
            switch try await apps.quitApp(at: app) {
            case .notRunning: break
            case .quit: stopped.append(app)
            case .stillRunning: throw AppRelocationError.appStillRunning
            }
        }
    }

    private func swap(_ incoming: URL, into target: URL, old: RelocationEntry?, backup: URL) throws {
        guard let old else {
            try files.move(incoming, to: target)
            return
        }
        try files.createFolder(backup.deletingLastPathComponent(), privateFolder: true)
        try files.move(target, to: backup)
        do {
            guard try files.entry(at: backup) == old else { throw AppRelocationError.occupied }
            try files.move(incoming, to: target)
        } catch {
            try restore(backup, to: target)
            throw error
        }
    }

    private func launch(_ target: URL, incoming: URL, placed: RelocationEntry, backup: URL?) async throws {
        do {
            try await apps.openApp(at: target)
        } catch {
            if await apps.isRunning(at: target) { return }
            guard let current = try? files.entry(at: target), current == placed else { throw AppRelocationError.couldNotRestore }
            try restore(target, to: incoming)
            if let backup { try restore(backup, to: target) }
            throw error
        }
    }

    private func restore(_ source: URL, to destination: URL) throws {
        do {
            try files.move(source, to: destination)
        } catch {
            throw AppRelocationError.couldNotRestore
        }
    }

    private func trashOldCopies(backup: URL?, target: URL) -> Bool {
        var backupTrashed = true
        if let backup {
            do { try files.trash(backup) } catch { backupTrashed = false }
        }
        for app in [systemApplications, userApplications].map(Self.app) where app != target {
            if let entry = try? files.entry(at: app), entry.bundleIdentifier == bundleIdentifier { try? files.trash(app) }
        }
        return backupTrashed
    }
}

public struct DiskRelocationFiles: RelocationFiles {
    public init() {}

    public func createFolder(_ url: URL, privateFolder: Bool) throws {
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: !privateFolder,
            attributes: privateFolder ? [.posixPermissions: 0o700] : nil
        )
    }

    public func entry(at url: URL) throws -> RelocationEntry? {
        var info = stat()
        if lstat(url.path, &info) != 0 {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let identifier = info.st_mode & S_IFMT == S_IFDIR ? Self.bundleIdentifier(at: url) : nil
        return RelocationEntry(device: UInt64(bitPattern: Int64(info.st_dev)), inode: info.st_ino, bundleIdentifier: identifier)
    }

    public func copy(_ source: URL, to destination: URL) throws {
        try FileManager.default.copyItem(at: source, to: destination)
        try Self.removeQuarantine(from: destination)
    }

    public func move(_ source: URL, to destination: URL) throws {
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    public func remove(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    public func trash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    private static func removeQuarantine(from url: URL) throws {
        let contents = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
        let items = [url] + (contents?.compactMap { $0 as? URL } ?? [])
        for item in items where removexattr(item.path, "com.apple.quarantine", XATTR_NOFOLLOW) != 0 && errno != ENOATTR {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private static func bundleIdentifier(at url: URL) -> String? {
        let info = url.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: info),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return values["CFBundleIdentifier"] as? String
    }
}
#endif
