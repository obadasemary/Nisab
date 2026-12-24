import AppIntents
import NisabCore

struct WidgetProviderOption: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Provider", table: "Shared")
    )
    static let defaultQuery = WidgetProviderQuery()

    let id: String
    let isAvailable: Bool

    var displayRepresentation: DisplayRepresentation {
        let title = LocalizedStringResource(stringLiteral: id.prefix(1).uppercased() + id.dropFirst())
        if isAvailable {
            return DisplayRepresentation(title: title)
        }
        return DisplayRepresentation(title: title, subtitle: LocalizedStringResource("Unavailable", table: "Shared"))
    }
}

struct WidgetProviderQuery: EntityQuery {
    var store: (any WidgetReadingStore)? = WidgetData.file

    @concurrent
    func suggestedEntities() async throws -> [WidgetProviderOption] {
        var seen = Set<String>()
        return identifiers.filter { seen.insert($0).inserted }.map { WidgetProviderOption(id: $0, isAvailable: true) }
    }

    @concurrent
    func entities(for identifiers: [String]) async throws -> [WidgetProviderOption] {
        let available = Set(self.identifiers)
        return identifiers.map { WidgetProviderOption(id: $0, isAvailable: available.contains($0)) }
    }

    private var identifiers: [String] {
        store?.load()?.providers.map(\.provider) ?? []
    }
}
