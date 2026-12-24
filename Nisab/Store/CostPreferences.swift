import Foundation
import NisabCore
import Observation

@Observable @MainActor
final class CostPreferences {
    static let rangeKey = "costRangeDays"
    static let measureKey = "costMeasure"

    @ObservationIgnored private let defaults: UserDefaults

    var range: CostRange {
        didSet { defaults.set(range.rawValue, forKey: Self.rangeKey) }
    }
    var measure: CostMeasure {
        didSet { defaults.set(measure.rawValue, forKey: Self.measureKey) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        range = CostRange(rawValue: defaults.integer(forKey: Self.rangeKey)) ?? .month
        measure = defaults.string(forKey: Self.measureKey).flatMap(CostMeasure.init(rawValue:)) ?? .cost
    }
}
