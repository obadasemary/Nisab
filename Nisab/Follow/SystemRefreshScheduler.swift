import BackgroundTasks
import Foundation

@MainActor
struct SystemRefreshScheduler: RefreshScheduler {
    static let identifier = (Bundle.main.bundleIdentifier ?? "") + ".follow-refresh"
    private(set) static var isRegistered = false

    func register(_ handler: @escaping @MainActor (any RefreshTask) -> Void) -> Bool {
        guard !Self.isRegistered else { return false }
        Self.isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: .main) { @Sendable task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { handler(SystemRefreshTask(task)) }
        }
        return Self.isRegistered
    }

    func submit(earliest: Date) throws {
        let request = BGAppRefreshTaskRequest(identifier: Self.identifier)
        request.earliestBeginDate = earliest
        try BGTaskScheduler.shared.submit(request)
    }

    func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
    }
}

@MainActor
private final class SystemRefreshTask: RefreshTask {
    private let task: BGTask

    init(_ task: BGTask) {
        self.task = task
    }

    var onExpiration: (@MainActor () -> Void)? {
        didSet {
            guard let onExpiration else {
                task.expirationHandler = nil
                return
            }
            task.expirationHandler = { @Sendable in
                Task { @MainActor in onExpiration() }
            }
        }
    }

    func complete(success: Bool) {
        task.setTaskCompleted(success: success)
    }
}
