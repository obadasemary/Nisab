import SwiftUI
import UIKit

struct FollowUpdatesSection: View {
    @Environment(NotificationPermission.self) private var permission
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let updates: FollowUpdates

    var body: some View {
        Section {
            if updates.isLimited {
                Label(updates.text, systemImage: symbol)
            } else {
                Text(updates.text)
            }
            if let returnText = updates.returnText {
                Label(returnText, systemImage: "clock")
            }
            if let quietText = updates.quietText {
                Label(quietText, systemImage: "moon")
            }
            button
                .accessibilityIdentifier("followUpdates")
        }
    }

    private var symbol: String {
        switch updates.notice {
        case .backgroundRefreshOff: "arrow.clockwise"
        case .notificationsOff, .alertsOff, .providersOff, .normal: "bell.slash"
        }
    }

    private var button: some View {
        action.themeLink()
    }

    @ViewBuilder
    private var action: some View {
        switch updates.action {
        case .openSettings:
            Button("Open Settings") { open(UIApplication.openSettingsURLString) }
        case .openNotificationSettings:
            Button("Open Settings") { open(UIApplication.openNotificationSettingsURLString) }
        case .askForNotifications:
            Button {
                Task { await permission.requestIfNeeded() }
            } label: {
                Text("Turn On Notifications", comment: "Button. Shows the iOS question about notifications")
            }
        case .openAlerts:
            Button {
                dismiss()
                router.openAlerts()
            } label: {
                Text("Open Alerts", comment: "Button. Alerts is the name of the tab")
            }
        }
    }

    private func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        openURL(url)
    }
}
