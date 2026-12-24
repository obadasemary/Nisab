#if os(macOS)
import Darwin
import Foundation
import Testing
@testable import NisabCore

@Suite struct AppRelocatorTests {
    @Test func locationUsesTheActualParent() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let alias = fixture.system.appending(path: "Alias.app")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: fixture.source)

        #expect(fixture.relocator().isInstalled(fixture.target))
        #expect(!fixture.relocator().isInstalled(fixture.system.appending(path: "nested/NisabBridge.app")))
        #expect(!fixture.relocator().isInstalled(alias))
        #expect(!fixture.relocator().isInstalled(fixture.source))
        #expect(!fixture.relocator().isInstalled(fixture.root.appending(path: "Volumes/NisabBridge/NisabBridge.app")))
        #expect(!fixture.relocator().isInstalled(fixture.root.appending(path: "AppTranslocation/session/d/NisabBridge.app")))
    }

    @Test func freshInstall() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let installed = try await fixture.relocator().relocate(fixture.source)
        #expect(installed.path == fixture.target.path)
        #expect(try fixture.marker(at: installed) == "new")
        #expect(try fixture.entries(in: fixture.system) == ["NisabBridge.app"])
        #expect(await fixture.apps.operations == ["open"])
    }

    @Test func installedCopyIsNotQuarantined() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let paths = ["", "Contents", "Contents/Info.plist", "Contents/marker"]
        let flag = Array("0083;00000000;Safari;".utf8)
        for path in paths {
            #expect(setxattr(fixture.source.appending(path: path).path, "com.apple.quarantine", flag, flag.count, 0, 0) == 0)
        }
        let installed = try await fixture.relocator().relocate(fixture.source)
        for path in paths {
            #expect(getxattr(fixture.source.appending(path: path).path, "com.apple.quarantine", nil, 0, 0, 0) > 0)
            #expect(getxattr(installed.appending(path: path).path, "com.apple.quarantine", nil, 0, 0, 0) == -1)
        }
    }

    @Test func failedFreshLaunchRemovesTheNewCopy() async throws {
        let fixture = try Fixture(launchFails: true)
        defer { fixture.cleanUp() }
        await #expect(throws: AppRelocationError.couldNotMove) {
            try await fixture.relocator().relocate(fixture.source)
        }
        #expect(try fixture.entries(in: fixture.system).isEmpty)
    }

    @Test func replacesOnlyAfterQuitting() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        _ = try await fixture.relocator().relocate(fixture.source)
        #expect(try fixture.marker(at: fixture.target) == "new")
        #expect(try fixture.marker(at: fixture.trash) == "old")
        #expect(await fixture.apps.operations == ["quit", "open"])
    }

    @Test func fallsBackWhenSystemApplicationsIsUnwritable() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let installed = try await fixture.relocator(denied: fixture.system).relocate(fixture.source)
        #expect(installed.deletingLastPathComponent().standardizedFileURL == fixture.user.standardizedFileURL)
        #expect(try fixture.entries(in: fixture.system).isEmpty)
    }

    @Test(arguments: [Fault.copy, .swap, .launch])
    func failureKeepsTheOriginal(fault: Fault) async throws {
        let fixture = try Fixture(launchFails: fault == .launch)
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        await #expect(throws: AppRelocationError.self) {
            try await fixture.relocator(fault: fault).relocate(fixture.source)
        }
        #expect(try fixture.marker(at: fixture.target) == "old")
        #expect(try fixture.entries(in: fixture.system) == ["NisabBridge.app"])
        let operations = await fixture.apps.operations
        #expect(operations == (fault == .copy ? [] : fault == .swap ? ["quit", "open"] : ["quit", "open", "open"]))
    }

    @Test func reportedLaunchFailureKeepsARunningNewCopy() async throws {
        let fixture = try Fixture(launchFails: true, runsAnyway: true)
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        _ = try await fixture.relocator().relocate(fixture.source)
        #expect(try fixture.marker(at: fixture.target) == "new")
        #expect(try fixture.marker(at: fixture.trash) == "old")
    }

    @Test func trashFailureKeepsTheNewCopy() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        _ = try await fixture.relocator(fault: .trash).relocate(fixture.source)
        #expect(try fixture.marker(at: fixture.target) == "new")
        let staging = try #require(try fixture.entries(in: fixture.system).first { $0.hasPrefix(".NisabBridge-") })
        let kept = fixture.system.appending(path: "\(staging)/Previous/NisabBridge.app", directoryHint: .isDirectory)
        #expect(try fixture.marker(at: kept) == "old")
    }

    @Test func failedRestoreReopensTheOtherQuitCopy() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        let other = fixture.user.appending(path: "NisabBridge.app", directoryHint: .isDirectory)
        try fixture.makeOldApp(at: other)
        await #expect(throws: AppRelocationError.couldNotRestore) {
            try await fixture.relocator(fault: .restore).relocate(fixture.source)
        }
        #expect(await fixture.apps.opened == [other.standardizedFileURL])
    }

    @Test func unreadableNewCopyKeepsTheBackup() async throws {
        let fixture = try Fixture(launchFails: true)
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        await #expect(throws: AppRelocationError.couldNotRestore) {
            try await fixture.relocator(fault: .recheck).relocate(fixture.source)
        }
        let staging = try #require(try fixture.entries(in: fixture.system).first { $0.hasPrefix(".NisabBridge-") })
        let kept = fixture.system.appending(path: "\(staging)/Previous/NisabBridge.app", directoryHint: .isDirectory)
        #expect(try fixture.marker(at: kept) == "old")
    }

    @Test func oldCopyInTheOtherFolderIsQuitAndTrashed() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let other = fixture.user.appending(path: "NisabBridge.app", directoryHint: .isDirectory)
        try fixture.makeOldApp(at: other)
        _ = try await fixture.relocator().relocate(fixture.source)
        #expect(try fixture.marker(at: fixture.target) == "new")
        #expect(try fixture.marker(at: fixture.trash) == "old")
        #expect(try fixture.entries(in: fixture.user).isEmpty)
        #expect(await fixture.apps.operations == ["quit", "open"])
    }

    @Test(arguments: [false, true]) func rejectsForeignTarget(symlink: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        if symlink {
            try FileManager.default.createSymbolicLink(at: fixture.target, withDestinationURL: fixture.source)
        } else {
            try fixture.makeOldApp(identifier: "other.app")
        }
        await #expect(throws: AppRelocationError.occupied) {
            try await fixture.relocator().relocate(fixture.source)
        }
        #expect(try fixture.entries(in: fixture.system) == ["NisabBridge.app"])
        #expect(await fixture.apps.operations.isEmpty)
    }

    @Test func unresponsiveAppKeepsOriginal() async throws {
        let fixture = try Fixture(willQuit: false)
        defer { fixture.cleanUp() }
        try fixture.makeOldApp()
        await #expect(throws: AppRelocationError.appStillRunning) {
            try await fixture.relocator().relocate(fixture.source)
        }
        #expect(try fixture.marker(at: fixture.target) == "old")
        #expect(try fixture.entries(in: fixture.system) == ["NisabBridge.app"])
        #expect(await fixture.apps.operations == ["quit"])
    }

    enum Fault: Sendable {
        case copy, swap, trash, launch, restore, recheck
    }

    private struct Fixture {
        static let identifier = "test.NisabBridge"
        let root: URL
        let system: URL
        let user: URL
        let source: URL
        let trash: URL
        let apps: FakeApps
        var target: URL { system.appending(path: "NisabBridge.app", directoryHint: .isDirectory) }

        init(willQuit: Bool = true, launchFails: Bool = false, runsAnyway: Bool = false) throws {
            root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            system = root.appending(path: "system", directoryHint: .isDirectory)
            user = root.appending(path: "user", directoryHint: .isDirectory)
            source = root.appending(path: "Downloads/NisabBridge.app", directoryHint: .isDirectory)
            trash = root.appending(path: "trashed.app", directoryHint: .isDirectory)
            apps = FakeApps(willQuit: willQuit, launchFails: launchFails, runsAnyway: runsAnyway)
            try FileManager.default.createDirectory(at: system, withIntermediateDirectories: true)
            try Self.makeApp(at: source, identifier: Self.identifier, marker: "new")
        }

        func cleanUp() { try? FileManager.default.removeItem(at: root) }

        func makeOldApp(at url: URL? = nil, identifier: String = Self.identifier) throws {
            try Self.makeApp(at: url ?? target, identifier: identifier, marker: "old")
        }

        private static func makeApp(at url: URL, identifier: String, marker: String) throws {
            let contents = url.appending(path: "Contents", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
            try info.write(to: contents.appending(path: "Info.plist"))
            try Data(marker.utf8).write(to: contents.appending(path: "marker"))
        }

        func marker(at url: URL) throws -> String {
            try String(contentsOf: url.appending(path: "Contents/marker"), encoding: .utf8)
        }

        func entries(in url: URL) throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: url.path)
        }

        func relocator(denied: URL? = nil, fault: Fault? = nil) -> AppRelocator {
            AppRelocator(
                systemApplications: system, userApplications: user, bundleIdentifier: Self.identifier,
                files: FakeFiles(trashURL: trash, denied: denied, fault: fault), apps: apps
            )
        }
    }

    private actor FakeApps: RelocationApplications {
        let willQuit: Bool
        let launchFails: Bool
        let runsAnyway: Bool
        private(set) var operations: [String] = []
        private(set) var opened: [URL] = []

        init(willQuit: Bool, launchFails: Bool, runsAnyway: Bool) {
            self.willQuit = willQuit
            self.launchFails = launchFails
            self.runsAnyway = runsAnyway
        }

        func quitApp(at url: URL) async throws -> RelocationQuit {
            guard FileManager.default.fileExists(atPath: url.path) else { return .notRunning }
            operations.append("quit")
            return willQuit ? .quit : .stillRunning
        }

        func isRunning(at url: URL) async -> Bool { runsAnyway }

        func openApp(at url: URL) async throws {
            operations.append("open")
            opened.append(url.standardizedFileURL)
            if launchFails { throw CocoaError(.fileReadUnknown) }
        }
    }

    private struct FakeFiles: RelocationFiles {
        let trashURL: URL
        let denied: URL?
        let fault: Fault?
        private let disk = DiskRelocationFiles()

        func createFolder(_ url: URL, privateFolder: Bool) throws {
            if url.deletingLastPathComponent().standardizedFileURL == denied?.standardizedFileURL {
                throw CocoaError(.fileWriteNoPermission)
            }
            try disk.createFolder(url, privateFolder: privateFolder)
        }

        func entry(at url: URL) throws -> RelocationEntry? {
            let marker = try? String(contentsOf: url.appending(path: "Contents/marker"), encoding: .utf8)
            if fault == .recheck, url.lastPathComponent == "NisabBridge.app", marker == "new" { throw CocoaError(.fileReadUnknown) }
            return try disk.entry(at: url)
        }

        func copy(_ source: URL, to destination: URL) throws {
            if fault == .copy { throw CocoaError(.fileWriteUnknown) }
            try disk.copy(source, to: destination)
        }

        func move(_ source: URL, to destination: URL) throws {
            if [.swap, .restore].contains(fault) && source.lastPathComponent == "Incoming.app" { throw CocoaError(.fileWriteUnknown) }
            if fault == .restore && source.deletingLastPathComponent().lastPathComponent == "Previous" {
                throw CocoaError(.fileWriteUnknown)
            }
            try disk.move(source, to: destination)
        }

        func remove(_ url: URL) throws { try disk.remove(url) }

        func trash(_ url: URL) throws {
            if fault == .trash { throw CocoaError(.fileWriteUnknown) }
            try disk.move(url, to: trashURL)
        }
    }
}
#endif
