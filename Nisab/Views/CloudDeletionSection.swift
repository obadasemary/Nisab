import NisabCore
import SwiftUI

struct CloudDeletionSection: View {
    let deletion: CloudDataDeletion
    let isClearing: Bool

    @State private var isConfirming = false

    var body: some View {
        Section {
            Button(role: .destructive) {
                Task { isConfirming = await deletion.confirm() }
            } label: {
                Text("Delete data from iCloud").themeDestructive()
            }
                .disabled(isClearing || deletion.state == .deleting)
                .alert("Delete all Nisab data from iCloud?", isPresented: $isConfirming) {
                    Button("Delete", role: .destructive) {
                        Task { await deletion.run() }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("""
                    This deletes your usage, cost, history, alerts, alert settings and device list from iCloud for all your devices, \
                    and clears this device’s copy. You can’t undo this.

                    First quit Nisab Bridge on every Mac and delete Nisab from your other devices. Otherwise your data can be uploaded again.
                    """)
                }
            status
        } footer: {
            Text("""
            First quit Nisab Bridge on every Mac and delete Nisab from your other iPhones and iPads. \
            Until then, they keep their copies and can upload data again.
            """).themeNote()
        }
        .onChange(of: deletion.state) { _, state in
            if let message = Self.message(for: state) { AccessibilityNotification.Announcement(message).post() }
        }
    }

    @ViewBuilder
    private var status: some View {
        if deletion.state == .deleting {
            ProgressView(value: deletion.progress) {
                Text("Deleting… Keep Nisab open until it finishes.")
                    .font(.footnote)
            }
        } else if let message = Self.message(for: deletion.state) {
            Label(message, systemImage: deletion.state == .deleted ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.footnote)
        }
    }

    static func message(for state: CloudDataDeletion.State) -> String? {
        switch state {
        case .idle, .deleting:
            nil
        case .deleted:
            String(localized: "Your Nisab data was deleted from iCloud, and this device’s copy was cleared.", locale: DisplayLocale.current)
        case .failed(.notStarted):
            String(localized: "Nothing was deleted. Check your internet connection and that you’re signed in to iCloud, then try again.", locale: DisplayLocale.current)
        case .failed(.unfinished):
            String(
                localized: """
                The deletion didn’t finish. Try again in a few minutes. \
                If it fails again, check your internet connection and iCloud sign-in, and quit Nisab Bridge on every Mac.
                """,
                locale: DisplayLocale.current
            )
        case .failed(.recordsLeft):
            String(localized: "Some data is still in iCloud. Quit Nisab Bridge on every Mac, delete Nisab from your other devices, then try again.", locale: DisplayLocale.current)
        }
    }
}
