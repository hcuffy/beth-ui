import Foundation

struct McpServerFailure: ClassifiedError {
    let serverName: String
    let cause: any Error

    var failureKind: FailureKind {
        (cause as? any ClassifiedError)?.failureKind ?? .transient
    }

    var message: String {
        let reason = (cause as? any ClassifiedError)?.message ?? cause.localizedDescription
        return "\(serverName): \(reason)"
    }
}
