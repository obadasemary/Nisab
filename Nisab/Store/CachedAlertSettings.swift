import Foundation
import NisabCore
import SwiftData

@Model
final class CachedAlertSettings {
    #if DEBUG
    static let currentID = "latest-Development"
    #else
    static let currentID = "latest-Production"
    #endif

    @Attribute(.unique) var id: String
    var settingsJSON: Data
    var isDirty: Bool

    init(_ settings: AlertSettings, isDirty: Bool) {
        id = Self.currentID
        settingsJSON = Self.encode(settings)
        self.isDirty = isDirty
    }

    func update(from settings: AlertSettings, isDirty: Bool) {
        settingsJSON = Self.encode(settings)
        self.isDirty = isDirty
    }

    var settings: AlertSettings? {
        try? JSONDecoder().decode(AlertSettings.self, from: settingsJSON)
    }

    static func current(in context: ModelContext) throws -> CachedAlertSettings? {
        let id = currentID
        var descriptor = FetchDescriptor<CachedAlertSettings>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private static func encode(_ settings: AlertSettings) -> Data {
        (try? JSONEncoder().encode(settings)) ?? Data()
    }
}
