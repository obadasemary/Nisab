#if os(macOS)
import Foundation

public enum BridgeUpdateText {
    public static func needsNewerMacOS(_ minimum: String, locale: Locale = DisplayLocale.current, sentence: (_ system: String) -> String) -> String {
        let system = DisplayText.isolated("macOS \(minimum)", locale: locale)
        return sentence(system).replacing("macOS \(system)", with: system)
    }
}
#endif
