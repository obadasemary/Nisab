import NisabCore
import SwiftUI

struct BridgeUpdateView: View {
    let updates: BridgeUpdates
    private var flow: BridgeUpdateFlow { updates.flow }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .available(let version) = flow.step {
                Button("Release Notes") { NSWorkspace.shared.open(BridgeUpdateSource.releaseNotes(for: version)) }
                    .buttonStyle(.link)
            }
            progress
            if case .failed(_, let detail) = flow.step, !detail.isEmpty {
                DisclosureGroup("Details") {
                    Text(detail)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack {
                buttons
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(24)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var progress: some View {
        switch flow.step {
        case .downloading(let received, let expected):
            ProgressView(value: flow.step.downloadedFraction)
            if expected > 0 {
                Text("\(size(min(received, expected))) of \(size(expected))", comment: "Download progress, such as 1.2 MB of 3 MB")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        case .checking, .preparing, .finishingSync, .installing:
            ProgressView().progressViewStyle(.linear)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var buttons: some View {
        switch flow.step {
        case .checking, .downloading:
            Button("Cancel", role: .cancel) { flow.close() }
                .keyboardShortcut(.cancelAction)
        case .available:
            Button("Skip This Version") { flow.choose(.skip) }
            Button("Later") { flow.choose(.later) }
                .keyboardShortcut(.cancelAction)
            Button("Download Update") { flow.choose(.install) }
                .keyboardShortcut(.defaultAction)
        case .ready:
            Button("Later") { flow.choose(.later) }
                .keyboardShortcut(.cancelAction)
            Button("Restart to Update") { flow.choose(.install) }
                .keyboardShortcut(.defaultAction)
        case .availableOnPage(_, let page):
            Button("Cancel", role: .cancel) { flow.close() }
                .keyboardShortcut(.cancelAction)
            Button("Download") { updates.open(page) }
                .keyboardShortcut(.defaultAction)
        case .notInApplications:
            Button("Cancel", role: .cancel) { flow.close() }
                .keyboardShortcut(.cancelAction)
            Button("Show Setup Steps") { updates.openSetup() }
                .keyboardShortcut(.defaultAction)
        case .failed(let failure, _):
            Button("Close") { flow.close() }
                .keyboardShortcut(.cancelAction)
            if failure != .notVerified {
                Button("Open Release Page") { updates.open(BridgeUpdateSource.releasePage) }
            }
            Button("Try Again") { updates.retry() }
                .keyboardShortcut(.defaultAction)
        case .upToDate, .noRelease, .needsNewerMacOS:
            Button("OK") { flow.close() }
                .keyboardShortcut(.defaultAction)
        case .idle, .preparing, .finishingSync, .installing:
            EmptyView()
        }
    }

    private var title: String {
        let locale = DisplayLocale.current
        return switch flow.step {
        case .idle: ""
        case .checking: String(localized: "Checking for updates…", locale: locale)
        case .upToDate: String(localized: "You have the latest version", locale: locale)
        case .noRelease: String(localized: "No Nisab Bridge release is published yet", locale: locale)
        case .notInApplications: String(localized: "Move Nisab Bridge to Applications first", locale: locale)
        case .available(let version), .availableOnPage(let version, _):
            String(localized: "Version \(version) is available", locale: locale, comment: "A version of Nisab Bridge, such as 0.2")
        case .needsNewerMacOS(let version, let minimum):
            BridgeUpdateText.needsNewerMacOS(minimum, locale: locale) { system in
                String(
                    localized: "Version \(version) needs \(system) or later", locale: locale,
                    comment: "A version of Nisab Bridge, then a macOS version such as macOS 26.0"
                )
            }
        case .downloading: String(localized: "Downloading the update…", locale: locale)
        case .preparing: String(localized: "Checking and preparing the update…", locale: locale)
        case .ready(let version):
            String(localized: "Version \(version) is ready to install", locale: locale, comment: "A version of Nisab Bridge, such as 0.2")
        case .finishingSync: String(localized: "Finishing the current sync…", locale: locale)
        case .installing: String(localized: "Installing the update…", locale: locale)
        case .failed(let failure, _): Self.title(failure, locale: locale)
        }
    }

    private var message: String? {
        let locale = DisplayLocale.current
        return switch flow.step {
        case .available:
            String(localized: "Nisab Bridge will download it now, and install it when you restart or quit Nisab Bridge.", locale: locale)
        case .ready:
            String(localized: "Restart Nisab Bridge to install it now. It is also installed when you quit Nisab Bridge.", locale: locale)
        case .needsNewerMacOS:
            String(localized: "Your current version keeps working.", locale: locale)
        case .notInApplications:
            String(localized: "It can’t update itself from a disk image or from Downloads.", locale: locale)
        case .finishingSync, .installing:
            String(localized: "Nisab Bridge will reopen by itself.", locale: locale)
        case .failed(let failure, _): Self.message(failure, locale: locale)
        default: nil
        }
    }

    private static func title(_ failure: BridgeUpdateFlow.Failure, locale: Locale) -> String {
        switch failure {
        case .check: String(localized: "Couldn’t check for updates", locale: locale)
        case .offline: String(localized: "Couldn’t connect to GitHub", locale: locale)
        case .notVerified: String(localized: "This update couldn’t be verified", locale: locale)
        case .noPermission: String(localized: "Nisab Bridge has no permission to update itself", locale: locale)
        case .install: String(localized: "Couldn’t install the update", locale: locale)
        }
    }

    private static func message(_ failure: BridgeUpdateFlow.Failure, locale: Locale) -> String {
        switch failure {
        case .check: String(localized: "Try again, or get the latest version from its release page.", locale: locale)
        case .offline: String(localized: "Check your internet connection, then try again.", locale: locale)
        case .notVerified: String(localized: "It was not installed. Your current version keeps working. Try again later.", locale: locale)
        case .noPermission:
            String(localized: "Ask an administrator of this Mac, or install it by hand from the release page.", locale: locale)
        case .install: String(localized: "Try again, or install it by hand from the release page.", locale: locale)
        }
    }

    private func size(_ bytes: UInt64) -> String {
        DisplayText.isolated(Int64(clamping: bytes).formatted(.byteCount(style: .file).locale(DisplayLocale.current)))
    }
}
