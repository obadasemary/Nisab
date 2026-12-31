import NisabCore
import SwiftUI

struct FollowSettingsView: View {
    let settings: FollowSettings
    let canNotify: Bool
    let followsOne: Bool
    let change: (FollowSettings) -> Void

    var body: some View {
        Section {
            FollowSettingMenu<FollowSettings.Announce>(
                title: Text("Announce the return with", comment: "Setting: how Nisab tells that a session should be back. Followed by Notification, Live Activity or Both"),
                options: [
                    .init(value: .notification, text: Text("Notification", comment: "Choice for how a return is announced")),
                    .init(value: .liveActivity, text: Text(
                        "Live Activity", comment: "Choice for how a return is announced. The name of the iOS feature, for one activity"
                    )),
                    .init(value: .both, text: Text("Both", comment: "Choice for how a return is announced: the notification and the Live Activity")),
                ],
                selection: binding(\.announce)
            )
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
            FollowSettingMenu<ReturnTiming>(
                title: Text("Announce", comment: "Setting: which returns are announced. Followed by After the lowest alert level or At every reset"),
                options: [
                    .init(value: .afterAlertLevel, text: Text(
                        "After the lowest alert level", comment: "Choice for which returns are announced: only when the session reached the lowest alert level"
                    )),
                    .init(value: .everyReset, text: Text("At every reset", comment: "Choice for which returns are announced")),
                ],
                selection: binding(\.timing)
            )
            .accessibilityIdentifier("followTiming")
            FollowSettingMenu<OldReadingShows>(
                title: Text(
                    "When the reading is old, the small view shows",
                    comment: "Setting: what the Dynamic Island shows. Followed by Reset timer or Time of the reading"
                ),
                options: [
                    .init(value: .resetTimer, text: Text("Reset timer", comment: "Choice for the small view of the Live Activity: the time left until the reset")),
                    .init(value: .readingTime, text: Text("Time of the reading", comment: "Choice for the small view of the Live Activity")),
                ],
                selection: binding(\.oldReadingShows)
            )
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
