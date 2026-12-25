import CloudKit

@MainActor
func firstAnswer<Value: Sendable>(within limit: Duration, of work: @escaping @MainActor () async throws -> Value) async throws -> Value {
    let answer = Answer<Value>()
    let working = Task {
        do {
            answer.settle(.success(try await work()))
        } catch {
            answer.settle(.failure(error))
        }
    }
    let timing = Task {
        try await Task.sleep(for: limit)
        answer.settle(.failure(CKError(.networkFailure)))
    }
    defer {
        working.cancel()
        timing.cancel()
    }
    return try await withTaskCancellationHandler {
        try await answer.value()
    } onCancel: {
        Task { @MainActor in answer.settle(.failure(CancellationError())) }
    }
}

@MainActor
private final class Answer<Value: Sendable> {
    private var result: Result<Value, any Error>?
    private var waiting: CheckedContinuation<Value, any Error>?

    func settle(_ result: Result<Value, any Error>) {
        guard self.result == nil else { return }
        self.result = result
        waiting?.resume(with: result)
        waiting = nil
    }

    func value() async throws -> Value {
        if let result { return try result.get() }
        return try await withCheckedThrowingContinuation { waiting = $0 }
    }
}
