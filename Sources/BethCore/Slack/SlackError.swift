import Foundation

public enum SlackError: ClassifiedError, Equatable, Sendable {
    case missingToken
    case unauthorized
    case missingScope(needed: String)
    case rateLimited(retryAfterSeconds: Int?)
    case http(status: Int)
    case transport(message: String)
    case decoding(message: String)
    case remote(code: String)

    public var message: String {
        switch self {
        case .missingToken: "No Slack token saved."
        case .unauthorized: "Slack rejected the token."
        case .missingScope(let needed): "The Slack token lacks the \(needed) scope."
        case .rateLimited(let seconds):
            seconds.map { "Slack rate limited Beth. Try again in \($0) s." } ?? "Slack rate limited Beth. Try again later."
        case .http(let status): "Slack answered with HTTP \(status)."
        case .transport(let message): message
        case .decoding(let message): "Unexpected answer from Slack: \(message)"
        case .remote(let code): "Slack answered with the error \(code)."
        }
    }

    public var failureKind: FailureKind {
        switch self {
        case .unauthorized, .missingScope, .missingToken: .permanent
        case .rateLimited(let seconds): .rateLimited(seconds: seconds)
        case .http, .transport, .decoding, .remote: .transient
        }
    }

    var isFatalForBatch: Bool {
        switch self {
        case .unauthorized, .rateLimited, .missingToken, .transport: true
        default: false
        }
    }
}
