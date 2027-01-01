import Accessibility
import NisabCore
import SwiftUI

struct SyncNowModel: Equatable {
    let showsButton: Bool
    let isEnabled: Bool
    let message: String?

    init(availability: RemoteAvailability, status: RemoteRepository.Status, isSample: Bool) {
        showsButton = availability == .on && !isSample
        switch status {
        case .asking, .syncing: isEnabled = false
        case .idle, .noAnswer, .slow, .notSent: isEnabled = true
        }
        message = isSample ? nil : Self.message(status)
    }

    static func settingsValue(_ availability: RemoteAvailability, isSample: Bool) -> String? {
        guard !isSample else { return nil }
        return switch availability {
        case .unknown: nil
        case .needsUpdate: String(localized: "Update Nisab Bridge", locale: DisplayLocale.current)
        case .off: String(localized: "Off on your Mac", locale: DisplayLocale.current)
        case .on: String(localized: "On", locale: DisplayLocale.current)
        }
    }

    private static func message(_ status: RemoteRepository.Status) -> String? {
        switch status {
        case .idle:
            nil
        case .asking:
            String(localized: "Asking your Mac to sync…", locale: DisplayLocale.current)
        case .syncing(let macName):
            String(localized: "\(DisplayText.isolated(macName)) is syncing…", locale: DisplayLocale.current, comment: "The name of the Mac")
        case .noAnswer:
            String(localized: "Your Mac didn’t answer. It may be asleep or offline. It syncs again when it’s back.", locale: DisplayLocale.current)
        case .slow:
            String(localized: "Your Mac is still working on it. New numbers will show up here.", locale: DisplayLocale.current)
        case .notSent(let message):
            message
        }
    }
}

struct SyncNowHeader: View {
    let title: Text
    let model: SyncNowModel
    let onSync: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                title
                    .foregroundStyle(.themeSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.showsButton {
                    Button("Sync Now", action: onSync)
                        .buttonStyle(.bordered)
                        .themeButtonLabel()
                        .disabled(!model.isEnabled)
                        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
                }
            }
            if let message = model.message {
                HStack(spacing: 8) {
                    if !model.isEnabled {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityHidden(true)
                    }
                    Text(message)
                        .foregroundStyle(.themeSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.subheadline)
        .wholeText()
        .onChange(of: model.message) { _, message in
            guard let message else { return }
            AccessibilityNotification.Announcement(message).post()
        }
    }
}
