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

    var color: Color {
        switch self {
        case .reserve: .green
        case .deficit: .orange
        case .neutral: .secondary
        }
    }
}
