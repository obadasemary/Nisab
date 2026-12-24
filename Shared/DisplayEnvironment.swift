import NisabCore
import SwiftUI

extension View {
    func displayEnvironment(locale: Locale = DisplayLocale.current) -> some View {
        let isRightToLeft = locale.language.characterDirection == .rightToLeft
        return environment(\.locale, locale)
            .environment(\.calendar, locale.calendar)
            .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
            .writingDirection(strategy: isRightToLeft ? .layoutBased : .default)
    }
}

extension Calendar {
    func dayAndMonth(_ date: Date) -> String {
        "\(component(.day, from: date))/\(component(.month, from: date))"
    }
}
