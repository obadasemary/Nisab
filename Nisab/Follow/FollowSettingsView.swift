import NisabCore
import SwiftUI

struct FollowSettingsView: View {
    let settings: FollowSettings
    let canNotify: Bool
    let followsOne: Bool
    let change: (FollowSettings) -> Void

    var body: some View {
        Section {
            Picker(selection: binding(\.announce)) {
                Text("Notification", comment: "Choice for how a return is announced").tag(FollowSettings.Announce.notification)
                Text("Live Activity", comment: "Choice for how a return is announced. The name of the iOS feature, for one activity")
                    .tag(FollowSettings.Announce.liveActivity)
                Text("Both", comment: "Choice for how a return is announced: the notification and the Live Activity").tag(FollowSettings.Announce.both)
            } label: {
                Text("Announce the return with", comment: "Setting: how Nisab tells that a session should be back. Followed by Notification, Live Activity or Both")
            }
            .accessibilityIdentifier("followAnnounce")
        } header: {
            Text("Following", comment: "Heading above the settings for the usage that is followed in a Live Activity")
                .textCase(nil)
        } footer: {
            if let note = settings.note(canNotify: canNotify) {
                Text(note)
            }
        }
        Section {
            Picker(selection: binding(\.timing)) {
                Text("After the lowest alert level", comment: "Choice for which returns are announced: only when the session reached the lowest alert level")
                    .tag(ReturnTiming.afterAlertLevel)
                Text("At every reset", comment: "Choice for which returns are announced").tag(ReturnTiming.everyReset)
            } label: {
                Text("Announce", comment: "Setting: which returns are announced. Followed by After the lowest alert level or At every reset")
            }
            .accessibilityIdentifier("followTiming")
            Picker(selection: binding(\.oldReadingShows)) {
                Text("Reset timer", comment: "Choice for the small view of the Live Activity: the time left until the reset").tag(OldReadingShows.resetTimer)
                Text("Time of the reading", comment: "Choice for the small view of the Live Activity").tag(OldReadingShows.readingTime)
            } label: {
                Text(
                    "When the reading is old, the small view shows",
                    comment: "Setting: what the Dynamic Island shows. Followed by Reset timer or Time of the reading"
                )
            }
            .disabled(!followsOne)
            .accessibilityIdentifier("followOldReading")
        }
    }

    private func binding<Value>(_ value: WritableKeyPath<FollowSettings, Value>) -> Binding<Value> {
        Binding {
            settings[keyPath: value]
        } set: {
            var changed = settings
            changed[keyPath: value] = $0
            change(changed)
        }
    }
}
