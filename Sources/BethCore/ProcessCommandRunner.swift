import Foundation

public struct ProcessCommandRunner: CommandRunner {
    public static let defaultTimeout: TimeInterval = 10

    private let timeout: TimeInterval

    public init(timeout: TimeInterval = ProcessCommandRunner.defaultTimeout) {
        self.timeout = timeout
    }

    public func run(_ request: CommandRequest) async throws -> CommandResult {
        let execution = ProcessExecution(request: request, timeout: timeout)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global().async { execution.start(continuation: continuation) }
            }
        } onCancel: {
            execution.cancel()
        }
    }
}
