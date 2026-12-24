import AppKit
import NisabCore

@MainActor
struct AppRelocationWorkspace: RelocationApplications {
    let bundleIdentifier: String

    func quitApp(at url: URL) async throws -> RelocationQuit {
        let running = runningApps(at: url)
        guard !running.isEmpty else { return .notRunning }
        for old in running where !old.terminate() && !old.isTerminated { return .stillRunning }
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(8)
        while !runningApps(at: url).isEmpty {
            guard clock.now < deadline else { return .stillRunning }
            try await clock.sleep(for: .milliseconds(100))
        }
        return .quit
    }

    func isRunning(at url: URL) async -> Bool {
        !runningApps(at: url).isEmpty
    }

    func openApp(at url: URL) async throws {
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: options)
        guard !app.isTerminated, app.bundleIdentifier == bundleIdentifier,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
        else { throw AppRelocationError.couldNotMove }
    }

    private func runningApps(at url: URL) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).filter {
            !$0.isTerminated && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
                && $0.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
        }
    }
}
