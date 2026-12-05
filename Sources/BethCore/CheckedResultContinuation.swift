public nonisolated(nonsending) func withCheckedResultContinuation<Value: Sendable>(
    _ body: (CheckedContinuation<Result<Value, any Error>, Never>) -> Void
) async throws -> Value {
    let result: Result<Value, any Error> = await withCheckedContinuation { body($0) }
    return try result.get()
}
