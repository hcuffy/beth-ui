extension McpTestError: ClassifiedError {
    public var failureKind: FailureKind {
        switch self {
        case .launchFailed, .needsLogin, .responseTooLarge: .permanent
        case .http(let status) where status == 401 || status == 403: .permanent
        case .http(let status) where status == 429: .rateLimited(seconds: nil)
        case .closed, .timedOut, .invalidResponse, .rpc, .http, .transport, .toolFailed: .transient
        }
    }
}

extension TMetricError: ClassifiedError {
    public var failureKind: FailureKind { .permanent }
}
