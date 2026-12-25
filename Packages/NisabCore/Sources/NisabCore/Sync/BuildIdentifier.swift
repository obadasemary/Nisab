import Foundation

enum BuildIdentifier: String {
    case appGroup = "NisabAppGroup"
    case cloudContainer = "NisabCloudContainer"

    private var prefix: String {
        switch self {
        case .appGroup: "group."
        case .cloudContainer: "iCloud."
        }
    }

    func value(in info: [String: Any]?) -> String? {
        guard let value = info?[rawValue] as? String, value.hasPrefix(prefix) else { return nil }
        let isComplete = value.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
        return isComplete ? value : nil
    }

    func required(in bundle: Bundle = .main) -> String {
        guard let value = value(in: bundle.infoDictionary) else {
            fatalError("\(rawValue) is missing or not valid in the Info.plist of \(bundle.bundlePath). Check Config/Signing.xcconfig and Config/Signing.local.xcconfig.")
        }
        return value
    }
}
