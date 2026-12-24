import Foundation

enum CoreStrings {
    static let bundle = Bundle.module
}

extension LocalizedStringResource.BundleDescription {
    static var core: Self { .atURL(CoreStrings.bundle.bundleURL) }
}
