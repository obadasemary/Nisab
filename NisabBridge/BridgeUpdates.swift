import AppKit
import NisabCore
import SwiftUI

@Observable
@MainActor
final class BridgeUpdates {
    struct Notice: Identifiable {
        let id = UUID()
        let result: BridgeUpdateChecker.Result
    }

    var notice: Notice?
    private(set) var isChecking = false
    private let checker = BridgeUpdateChecker()
    private var task: Task<Void, Never>?

    func check() {
        guard !isChecking, notice == nil else { return }
        isChecking = true
        task = Task {
            let result = await checker.check(runningVersion: BridgeVersion.current)
            guard !Task.isCancelled else { return }
            notice = Notice(result: result)
            isChecking = false
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        notice = nil
        isChecking = false
    }
}

struct BridgeUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    let result: BridgeUpdateChecker.Result

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.headline)
            if case .failed(let detail) = result {
                DisclosureGroup("Details") {
                    Text(detail)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            HStack {
                Spacer()
                if case .available(_, let pageURL) = result {
                    Button("Cancel", role: .cancel) { dismiss() }
                    Button("Download") {
                        NSWorkspace.shared.open(pageURL)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("OK") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 360)
    }

    private var title: String {
        switch result {
        case .upToDate: "You have the latest version"
        case .available(let version, _): "Version \(version) is available"
        case .noRelease: "No Nisab Bridge release is published yet"
        case .failed: "Couldn’t check for updates"
        }
    }
}
