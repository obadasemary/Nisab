import Foundation

@MainActor
public final class SyncPause {
    public private(set) var isOn = false

    public init() {}

    @discardableResult
    public func begin(waitingFor work: Task<Void, Never>?, limit: Duration = .seconds(30)) async -> Bool {
        isOn = true
        guard let work else { return true }
        let (results, continuation) = AsyncStream.makeStream(of: Bool.self)
        Task {
            await work.value
            continuation.yield(true)
        }
        let timer = Task {
            try await Task.sleep(for: limit)
            continuation.yield(false)
        }
        defer { timer.cancel() }
        for await finished in results { return finished }
        return false
    }

    public func end() {
        isOn = false
    }
}
