import NisabCore
import SwiftUI

extension PaceText.Tone {
    var symbol: String {
        switch self {
        case .reserve: "arrow.down.circle.fill"
        case .deficit: "exclamationmark.triangle.fill"
        case .neutral: "equal.circle.fill"
        }
    }
}
