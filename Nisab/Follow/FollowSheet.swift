import Accessibility
import NisabCore
import SwiftUI
import UIKit

struct FollowSheet: View {
    @Environment(DemoMode.self) private var demoMode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    let follow: FollowController
    private let canRefreshInBackground: @MainActor () -> Bool
    @State private var picker: FollowPicker
    @State private var isStarting = false
    @State private var hasFailed = false
    @State private var isBackgroundRefreshOn: Bool

    init(
        follow: FollowController, providers: [String],
        canRefreshInBackground: @escaping @MainActor () -> Bool = { UIApplication.shared.backgroundRefreshStatus == .available }
    ) {
        self.follow = follow
        self.canRefreshInBackground = canRefreshInBackground
        _isBackgroundRefreshOn = State(initialValue: canRefreshInBackground())
        _picker = State(initialValue: FollowPicker(saved: follow.choice, available: providers))
    }

    var body: some View {
        NavigationStack {
            List {
                notice
                if let updates = demoMode.followUpdates(for: picker.choice, canRefreshInBackground: isBackgroundRefreshOn) {
                    FollowUpdatesSection(updates: updates)
                }
                chosen
                others
                actions
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Follow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            isBackgroundRefreshOn = canRefreshInBackground()
            await follow.resume()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.backgroundRefreshStatusDidChangeNotification)) { _ in
            isBackgroundRefreshOn = canRefreshInBackground()
        }
        .onDisappear { follow.dismissStopped() }
    }

    @ViewBuilder
    private var notice: some View {
        if follow.status == .notAllowed {
            Section {
                Label("Live Activities are off for Nisab", systemImage: "exclamationmark.triangle")
                Button("Open Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    openURL(url)
                }
            }
        } else if follow.status == .stoppedBySystem {
            Section {
                Label("Following stopped", systemImage: "info.circle")
            }
        }
    }

    private var chosen: some View {
        Section {
            ForEach(picker.chosen, id: \.self) { provider in
                name(provider)
            }
            .onDelete { picker.remove(at: $0) }
            .onMove { picker.move(from: $0, to: $1) }
        } header: {
            Text("Choose up to 5, the most important first")
                .textCase(nil)
        }
    }

    @ViewBuilder
    private var others: some View {
        if !picker.others.isEmpty {
            Section {
                ForEach(picker.others, id: \.idWhenNotChosen) { provider in
                    Button {
                        picker.add(provider)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(picker.canAdd ? Color.green : .secondary)
                                .accessibilityHidden(true)
                            name(provider)
                        }
                    }
                    .foregroundStyle(picker.canAdd ? .primary : .secondary)
                    .disabled(!picker.canAdd)
                    .accessibilityIdentifier("addFollowed")
                }
            }
        }
    }

    private var actions: some View {
        Section {
            Button(action: start) {
                HStack {
                    Text(follow.status == .following ? "Update" : "Start Following")
                    if isStarting {
                        Spacer()
                        ProgressView().accessibilityHidden(true)
                    }
                }
            }
            .disabled(isStarting || follow.status == .notAllowed || !picker.canSubmit(isFollowing: follow.status == .following, current: follow.choice))
            .accessibilityIdentifier("startFollowing")
            if follow.status == .following {
                Button(role: .destructive) {
                    Task { await follow.stop() }
                } label: {
                    Text("Stop Following", tableName: "Shared")
                }
            }
        } footer: {
            if hasFailed { Text(Self.failure) }
        }
    }

    private static var failure: String {
        String(localized: "Could not start following. Check your internet connection, then try again.", locale: DisplayLocale.current)
    }

    private func name(_ provider: String) -> some View {
        Text(verbatim: ProviderCardModel.title(for: provider))
    }

    private func start() {
        isStarting = true
        hasFailed = false
        Task {
            let result = await demoMode.startFollowing(picker.choice)
            isStarting = false
            switch result {
            case .started: dismiss()
            case .noReading, .failed:
                hasFailed = true
                AccessibilityNotification.Announcement(Self.failure).post()
            case .notAllowed, .cancelled: break
            }
        }
    }
}

private extension String {
    var idWhenNotChosen: String { "add " + self }
}
