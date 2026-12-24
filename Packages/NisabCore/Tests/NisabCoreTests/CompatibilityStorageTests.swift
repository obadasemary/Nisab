#if os(macOS)
import Foundation
import Testing
@testable import NisabCore

@Suite struct CompatibilityStorageTests {
    private static func withStorage(_ body: (FileCompatibilityStorage, URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CompatibilityStorageTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(FileCompatibilityStorage(directory: directory), directory)
    }

    @Test func stateRoundTrips() throws {
        try Self.withStorage { storage, _ in
            let state = WatcherState(
                baseline: UsageShape(
                    helperBuild: "12",
                    providers: [ProviderShape(provider: "codex", cliVersion: "0.85.0", hasPrimary: true, hasSecondary: false)],
                    keyPaths: ["usage.primary.usedPercent"]
                ),
                cliVersion: "0.85.0",
                previousCliVersion: "0.84.0",
                cliUpdatedAt: Date(timeIntervalSince1970: 1_794_268_800),
                verdict: .degraded,
                issueLines: ["Codex: weekly limit missing in 0.85.0"]
            )
            try storage.saveState(state)
            let loaded = try storage.loadState()
            #expect(loaded == state)
        }
    }

    @Test func missingStateLoadsNil() throws {
        try Self.withStorage { storage, _ in
            let loaded = try storage.loadState()
            #expect(loaded == nil)
        }
    }

    @Test func sampleNameFormat() {
        let name = FileCompatibilityStorage.sampleName(
            date: Date(timeIntervalSince1970: 1_794_268_800),
            cliVersion: "0.85.0",
            verdict: .degraded
        )
        #expect(name == "usage-2026-11-10-v0.85.0-degraded")
    }

    @Test func sampleIsWrittenOnce() throws {
        try Self.withStorage { storage, directory in
            try storage.writeSampleIfAbsent(name: "usage-a", json: Data("first".utf8), notes: "first notes")
            try storage.writeSampleIfAbsent(name: "usage-a", json: Data("second".utf8), notes: "second notes")
            let samples = directory.appendingPathComponent("codexbar-samples")
            let json = try String(contentsOf: samples.appendingPathComponent("usage-a.json"), encoding: .utf8)
            let notes = try String(contentsOf: samples.appendingPathComponent("usage-a.md"), encoding: .utf8)
            #expect(json == "first")
            #expect(notes == "first notes")
        }
    }

    @Test func sampleWithOnlyNotesIsCompleted() throws {
        try Self.withStorage { storage, directory in
            let samples = directory.appendingPathComponent("codexbar-samples")
            try FileManager.default.createDirectory(at: samples, withIntermediateDirectories: true)
            try Data("stale notes".utf8).write(to: samples.appendingPathComponent("usage-b.md"))
            try storage.writeSampleIfAbsent(name: "usage-b", json: Data("body".utf8), notes: "new notes")
            let json = try String(contentsOf: samples.appendingPathComponent("usage-b.json"), encoding: .utf8)
            let notes = try String(contentsOf: samples.appendingPathComponent("usage-b.md"), encoding: .utf8)
            #expect(json == "body")
            #expect(notes == "new notes")
        }
    }

    @Test func pruneRemovesOldSamplesOnly() throws {
        try Self.withStorage { storage, directory in
            try storage.writeSampleIfAbsent(name: "old", json: Data("{}".utf8), notes: "old")
            try storage.writeSampleIfAbsent(name: "new", json: Data("{}".utf8), notes: "new")
            let samples = directory.appendingPathComponent("codexbar-samples")
            let now = Date()
            let backdated = now.addingTimeInterval(-31 * 86_400)
            for ext in ["json", "md"] {
                try FileManager.default.setAttributes(
                    [.modificationDate: backdated],
                    ofItemAtPath: samples.appendingPathComponent("old.\(ext)").path
                )
            }
            try storage.pruneSamples(olderThan: now.addingTimeInterval(-30 * 86_400))
            let remaining = try FileManager.default.contentsOfDirectory(atPath: samples.path).sorted()
            #expect(remaining == ["new.json", "new.md"])
        }
    }
}
#endif
