import Foundation

public enum ErrorText {
    public static let maxLength = 200
    public static let redaction = "<redacted>"

    public static func sanitize(_ text: String) -> String {
        let redacted = text.replacing(/[^\s@]+@[^\s@]+\.[A-Za-z]{2,}/, with: redaction)
        let collapsed = redacted.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxLength))
    }
}
