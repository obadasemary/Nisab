import Foundation

public enum ErrorText {
    public static let maxLength = 200
    public static let redaction = "<redacted>"

    public static func describe(_ error: any Error, locale: Locale = DisplayLocale.current) -> String {
        guard locale.language.languageCode != .english, isSystemError(error) else { return String(describing: error) }
        return code(of: error as NSError)
    }

    private static func isSystemError(_ error: any Error) -> Bool {
        type(of: error) is NSError.Type || error is any CustomNSError
    }

    private static func code(of error: NSError) -> String {
        let text = "Error Domain=\(error.domain) Code=\(error.code)"
        guard let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError else { return text }
        return "\(text) (\(code(of: cause)))"
    }

    public static func sanitize(_ text: String) -> String {
        let redacted = text.replacing(/[^\s@]+@[^\s@]+\.[A-Za-z]{2,}/, with: redaction)
            .replacing(/remote-(?:mac|device)-[A-Za-z0-9-]+/, with: redaction)
        let collapsed = redacted.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxLength))
    }
}
