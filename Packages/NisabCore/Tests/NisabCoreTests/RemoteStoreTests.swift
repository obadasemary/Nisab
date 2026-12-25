import CloudKit
import Testing
@testable import NisabCore

struct RemoteStoreTests {
    @Test func unknownTypeIsMissing() {
        #expect(CloudKitRemoteStore.queryError(CKError(.unknownItem)) as? RemoteStoreError == .typeMissing)
        #expect((CloudKitRemoteStore.queryError(CKError(.networkFailure)) as? CKError)?.code == .networkFailure)
    }
}
