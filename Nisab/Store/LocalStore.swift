import Foundation
import SwiftData

@MainActor
enum LocalStore {
    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: NisabApp.appGroup)?.appending(path: "Nisab.store")
    }

    static func canOpen(_ url: URL?, isProtectedDataAvailable: Bool) -> Bool {
        guard let url, !isProtectedDataAvailable else { return true }
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        return (try? file.read(upToCount: 1)) != nil
    }

    static func open(at url: URL?) throws -> ModelContainer {
        let schema = NisabApp.schema
        let configuration = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
