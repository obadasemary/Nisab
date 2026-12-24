import Foundation
import Testing
@testable import NisabCore

struct ObservationStorageTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ObservationStorageTests-\(UUID().uuidString)", isDirectory: true)

    private var url: URL {
        directory.appendingPathComponent("nested", isDirectory: true).appendingPathComponent("alert-observations-Development.json")
    }

    @Test func roundTrip() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = FileObservationStorage(url: url)
        let observations = [
            "claude": SessionObservation(
                usedPercent: 85.5,
                resetsAt: Date(timeIntervalSince1970: 1_793_214_000),
                windowMinutes: 300,
                observedAt: Date(timeIntervalSince1970: 1_793_213_400)
            ),
            "codex": SessionObservation(
                usedPercent: 5,
                resetsAt: Date(timeIntervalSince1970: 1_793_228_321),
                windowMinutes: nil,
                observedAt: Date(timeIntervalSince1970: 1_793_213_400)
            ),
        ]

        try storage.save(observations)

        #expect(try storage.load() == observations)
        let json = try String(contentsOf: url, encoding: .utf8)
        #expect(json.contains("2026-10-28T19:00:00Z"))
    }

    @Test func missingFileLoadsNil() throws {
        #expect(try FileObservationStorage(url: url).load() == nil)
    }

    @Test func garbageFileThrows() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)

        #expect(throws: (any Error).self) { try FileObservationStorage(url: url).load() }
    }
}
