import CloudKit
import NisabCore
import SwiftUI

@MainActor
enum SettingsAccountStatus {
    case live
    case sample

    var initialText: String {
        switch self {
        case .live: String(localized: "Checking…", locale: DisplayLocale.current)
        case .sample: String(localized: "Sample data", locale: DisplayLocale.current)
        }
    }

    func text(fetch: () async -> String) async -> String {
        switch self {
        case .live: await fetch()
        case .sample: initialText
        }
    }
}

struct SettingsView: View {
    let session: AppSession

    @Environment(DemoMode.self) private var demoMode
    @State private var fetchedAccountStatus: String?
    @State private var isClearing = false

    private var repository: SnapshotRepository { session.repository }

    var body: some View {
        NavigationStack {
            Form {
                sampleDataSection
                icloudSection
                macSection
                NotificationsSection()
                followingSection
                budgetSection
                dataSection
                if let deletion = session.deletion {
                    CloudDeletionSection(deletion: deletion, isClearing: isClearing)
                }
                aboutSection
            }
            .demoBar()
            .navigationTitle("Settings")
        }
        .task { fetchedAccountStatus = await session.accountStatus.text(fetch: Self.accountStatusText) }
    }

    private var sampleDataSection: some View {
        Section {
            Toggle("Sample data", isOn: Binding(
                get: { demoMode.isOn },
                set: { enabled in
                    if enabled { demoMode.start() } else { demoMode.stop() }
                }
            ))
        } footer: {
            Text("Fills the app with made-up numbers so you can look around. Nothing is saved.")
        }
    }

    private var icloudSection: some View {
        Section("iCloud") {
            LabeledContent("Account", value: fetchedAccountStatus ?? session.accountStatus.initialText)
            LabeledContent("Container") {
                Text(CloudRecords.container)
                    .font(.footnote)
                    .textSelection(.enabled)
            }
            let notYet = String(localized: "Not yet", locale: DisplayLocale.current, comment: "No fetch from iCloud so far")
            LabeledContent("Last fetch", value: repository.lastFetchAt.map(Self.timeText) ?? notYet)
        }
    }

    private var macSection: some View {
        Section("Mac") {
            let unknown = String(localized: "Unknown", locale: DisplayLocale.current)
            let macName = DisplayText.isolated(repository.heartbeat?.macName ?? repository.snapshot?.macName ?? unknown)
            LabeledContent(String(localized: "Name", locale: DisplayLocale.current, comment: "The name of the Mac"), value: macName)
            TimelineView(.periodic(from: .now, by: 60)) { context in
                LabeledContent("Last seen", value: lastSeen(now: demoMode.displayDate(at: context.date)))
            }
            LabeledContent("Helper version", value: repository.heartbeat?.helperVersion ?? unknown)
            if let value = SyncNowModel.settingsValue(session.remote.availability, isSample: session.sampleDate != nil) {
                LabeledContent("Sync from this device", value: value)
            }
            codexBarRows
            LabeledContent("Last error") {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(lastError)
                    if let details = helperError?.details() {
                        RawEnglishText(text: details)
                            .font(.footnote)
                    }
                }
                .multilineTextAlignment(.trailing)
            }
        }
    }

    @ViewBuilder
    private var codexBarRows: some View {
        if let heartbeat = repository.heartbeat {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                LabeledContent("CodexBar") {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(CompatibilityText.versionValue(heartbeat))
                        if let note = CompatibilityText.updateNote(heartbeat, now: demoMode.displayDate(at: context.date)) {
                            Text(note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.trailing)
                }
            }
            LabeledContent("Compatibility") {
                compatibilityStatus(heartbeat)
                    .multilineTextAlignment(.trailing)
            }
        } else {
            let unknown = String(localized: "Unknown", locale: DisplayLocale.current)
            LabeledContent("CodexBar", value: unknown)
            LabeledContent("Compatibility", value: unknown)
        }
    }

    @ViewBuilder
    private func compatibilityStatus(_ heartbeat: Heartbeat) -> some View {
        let status = CompatibilityText.status(heartbeat)
        switch heartbeat.compatibility {
        case .degraded, .unreadable: RawEnglishText(text: status)
        case .ok, nil: Text(status)
        }
    }

    private var followingSection: some View {
        Section("Following") {
            NavigationLink {
                FollowLookView(follow: session.follow)
                    .demoBar()
            } label: {
                FollowLookView.title(hasIsland: DeviceIsland.isPresent)
            }
            .accessibilityIdentifier("followLook")
        }
    }

    private var budgetSection: some View {
        Section {
            BudgetField(budget: session.budget)
        } header: {
            Text("Monthly budget")
        } footer: {
            if session.sampleDate == nil {
                Text("Stored on this device only.")
            }
        }
    }

    private var dataSection: some View {
        Section("Data") {
            Button("Clear local cache", role: .destructive) {
                Task { await clearCache() }
            }
            .disabled(isClearing || session.deletion?.state == .deleting)
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("Version", value: Self.appVersion)
            Link("Privacy Policy", destination: AppLinks.privacyPolicy)
            Link("Support", destination: AppLinks.support)
        } header: {
            Text("About")
        } footer: {
            Text("Nisab is not affiliated with OpenAI, Anthropic or Cursor.")
        }
    }

    private func lastSeen(now: Date) -> String {
        guard let heartbeat = repository.heartbeat else {
            return String(localized: "Never", locale: DisplayLocale.current, comment: "The Mac was never seen")
        }
        return Self.relativeText(heartbeat.lastSeenAt, now: now)
    }

    private var lastError: String {
        helperError?.text() ?? String(localized: "None", locale: DisplayLocale.current, comment: "No error")
    }

    private var helperError: HelperError? {
        guard let error = repository.heartbeat?.lastError, !error.isEmpty else { return nil }
        return HelperError(wireText: error)
    }

    private func clearCache() async {
        isClearing = true
        defer { isClearing = false }
        await session.clearCache()
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return DisplayText.isolated("\(version) (\(build))")
    }

    private static func accountStatusText() async -> String {
        do {
            let status = try await CKContainer(identifier: CloudRecords.container).accountStatus()
            return switch status {
            case .available: String(localized: "Signed in", locale: DisplayLocale.current)
            case .noAccount: String(localized: "Not signed in", locale: DisplayLocale.current)
            case .restricted: String(localized: "Restricted", locale: DisplayLocale.current, comment: "iCloud account status")
            case .couldNotDetermine: String(localized: "Could not be determined", locale: DisplayLocale.current)
            case .temporarilyUnavailable: String(localized: "Temporarily unavailable", locale: DisplayLocale.current)
            @unknown default: String(localized: "Unknown", locale: DisplayLocale.current)
            }
        } catch {
            return String(localized: "Could not be determined", locale: DisplayLocale.current)
        }
    }

    private static func timeText(_ date: Date) -> String {
        date.formatted(.display().hour().minute().second())
    }

    private static func relativeText(_ date: Date, now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = DisplayLocale.current
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
