#if os(macOS)
import CloudKit

public enum MacSetupInputs {
    public static func iCloudAvailable(_ status: CKAccountStatus?) -> Bool? {
        guard let status else { return nil }
        switch status {
        case .available: return true
        case .noAccount, .restricted: return false
        case .couldNotDetermine, .temporarilyUnavailable: return nil
        @unknown default: return nil
        }
    }

    public static func codexReading(providers: [ProviderUsage], published: Bool) -> MacSetup.CodexReading {
        let codex = providers.filter { $0.provider == "codex" }
        if codex.contains(where: { $0.error != nil }) { return .failed }
        return published && !codex.isEmpty ? .healthy : .unknown
    }

    public static func installFailure(_ error: any Error, codexBarFound: Bool) -> MacSetup.InstallProgress {
        if error is CancellationError { return .idle }
        switch error as? InstallError {
        case .alreadyInstalled:
            return codexBarFound ? .idle : .failed(SetupText.codexBarUnavailable)
        case let error?:
            return .failed(error.message)
        case nil:
            return .failed(SetupText.codexBarInstallFailed)
        }
    }

    public static func setupCompleted(stored: Bool?, loadState: () throws -> WatcherState?) -> Bool {
        stored ?? MacSetup.wasSetUpBefore(state: try? loadState())
    }
}
#endif
