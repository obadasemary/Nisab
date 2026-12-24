#if os(macOS)
import Foundation
import Security

public protocol SignatureChecking: Sendable {
    func verify(_ app: URL) throws
}

public struct CodexBarSignatureCheck: SignatureChecking {
    private static let requirement = #"anchor apple generic and identifier "com.steipete.codexbar" and certificate leaf[subject.OU] = "Y5PE65HELJ""#

    public init() {}

    public func verify(_ app: URL) throws {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckNestedCode | kSecCSCheckAllArchitectures)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess,
              let code,
              SecRequirementCreateWithString(Self.requirement as CFString, [], &requirement) == errSecSuccess,
              let requirement,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
            throw InstallError.notVerified
        }
    }
}
#endif
