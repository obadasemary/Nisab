@MainActor
final class SerialQueue {
    private var tail: Task<Void, Never>?

    func run<Value: Sendable>(_ operation: @escaping @MainActor () async -> Value) async -> Value {
        let previous = tail
        let task = Task { @MainActor in
            await previous?.value
            return await operation()
        }
        tail = Task { _ = await task.value }
        return await task.value
    }
}
