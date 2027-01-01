import NisabCore
import SwiftUI
import UIKit

struct NotificationsSection: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(NotificationPermission.self) private var permission
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section("Notifications") {
            if demoMode.isOn {
                LabeledContent("Status", value: String(localized: "Sample data", locale: DisplayLocale.current))
            } else {
                LabeledContent("Status", value: statusText)
                Button("Open notification settings") {
                    guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
                    openURL(url)
                }
                .themeLink()
            }
        }
    }

    private var statusText: String {
        switch permission.state {
        case .unknown: String(localized: "Checking…", locale: DisplayLocale.current)
        case .notDetermined: String(localized: "Not asked yet", locale: DisplayLocale.current, comment: "Notification permission")
        case .granted: String(localized: "On", locale: DisplayLocale.current, comment: "Notifications are on")
        case .denied: String(localized: "Off", locale: DisplayLocale.current, comment: "Notifications are off")
        }
    }
}
