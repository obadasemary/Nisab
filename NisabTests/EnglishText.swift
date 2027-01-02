import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    static var comparesWithEnglish: Self {
        .enabled(if: Bundle.main.preferredLocalizations.first == "en", "Compares with the English text")
    }
}
