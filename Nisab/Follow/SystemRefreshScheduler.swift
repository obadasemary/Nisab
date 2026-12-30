import BackgroundTasks
import Foundation

@MainActor
struct SystemRefreshScheduler: RefreshScheduler {
    static let identifier = (Bundle.main.bundleIdentifier ?? "") + ".follow-refresh"
    private(set) static var isRegistered = false
    private static var handler: (@MainActor (any RefreshTask) -> Void)?
    private static var onEarlyTask: (@MainActor () -> Void)?

    func register(_ handler: @escaping @MainActor (any RefreshTask) -> Void) -> Bool {
        guard Self.handler == nil else { return false }
        Self.handler = handler
        return Self.listen()
    }

    static func listen(onEarlyTask: @escaping @MainActor () -> Void) {
        self.onEarlyTask = onEarlyTask
        listen()
    }

    @discardableResult private static func listen() -> Bool {
        guard !isRegistered else { return true }
        isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { @Sendable task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { run(SystemRefreshTask(task)) }
        }
        return isRegistered
    }

    private static func run(_ task: any RefreshTask) {
        if handler == nil { onEarlyTask?() }
        guard let handler else {
            task.complete(success: false)
            return
        }
        handler(task)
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
