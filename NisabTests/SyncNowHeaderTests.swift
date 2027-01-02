import NisabCore
import SwiftUI
import Testing
@testable import Nisab

struct SyncNowHeaderTests {
    private func model(
        _ status: RemoteRepository.Status = .idle, availability: RemoteAvailability = .on, isSample: Bool = false
    ) -> SyncNowModel {
        SyncNowModel(availability: availability, status: status, isSample: isSample)
    }

    @Test func buttonNeedsAMacThatAllowsIt() {
        #expect(model().showsButton)
        for availability in [RemoteAvailability.unknown, .needsUpdate, .off] {
            #expect(!model(availability: availability).showsButton)
        }
        #expect(!model(isSample: true).showsButton)
        #expect(model(.asking, isSample: true).message == nil)
    }

    @Test(.comparesWithEnglish, arguments: [
        (RemoteRepository.Status.idle, true, nil),
        (.asking, false, "Asking your Mac to sync…"),
        (.syncing(macName: "MacBook Pro"), false, "MacBook Pro is syncing…"),
        (.noAnswer, true, "Your Mac didn’t answer. It may be asleep or offline. It syncs again when it’s back."),
        (.slow, true, "Your Mac is still working on it. New numbers will show up here."),
        (.notSent("Not sent"), true, "Not sent"),
    ])
    func statusText(_ status: RemoteRepository.Status, _ isEnabled: Bool, _ message: String?) {
        #expect(model(status).isEnabled == isEnabled)
        #expect(model(status).message == message)
    }

    @Test func messageStaysWhenTheButtonGoes() {
        #expect(model(.noAnswer, availability: .needsUpdate).message != nil)
    }

    @Test(.comparesWithEnglish) func settingsRow() {
        #expect(SyncNowModel.settingsValue(.on, isSample: false) == "On")
        #expect(SyncNowModel.settingsValue(.off, isSample: false) == "Off on your Mac")
        #expect(SyncNowModel.settingsValue(.needsUpdate, isSample: false) == "Update Nisab Bridge")
        #expect(SyncNowModel.settingsValue(.unknown, isSample: false) == nil)
        #expect(SyncNowModel.settingsValue(.on, isSample: true) == nil)
    }
}
