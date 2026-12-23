extension TaskClientError: ClassifiedError {
    public var failureKind: FailureKind {
        switch self {
        case .missingToken, .invalidBaseUrl, .unauthorized, .forbidden: .permanent
        case .rateLimited: .rateLimited(seconds: nil)
        case .http, .transport, .decoding, .remote: .transient
        }
    }
}
