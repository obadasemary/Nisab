import Foundation

public enum CoreStrings {
    static let bundle = Bundle.module

    public static func load() {
        _ = bundle
    }
}

extension LocalizedStringResource.BundleDescription {
    static var core: Self { .atURL(CoreStrings.bundle.bundleURL) }
}
