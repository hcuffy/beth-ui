public enum ConnectorStartError: ClassifiedError, Equatable, Sendable {
    case tokenNotSaved
    case portInUse(Int)
    case serverFailed(String)

    public init(_ error: ConnectorServerError, port: Int) {
        switch error {
        case .portInUse: self = .portInUse(port)
        case .system(let reason): self = .serverFailed(reason)
        }
    }

    public var failureKind: FailureKind { .permanent }

    public var message: String {
        switch self {
        case .tokenNotSaved: "The access token could not be saved to the Keychain."
        case .portInUse(let port): "Port \(port) is already in use."
        case .serverFailed(let reason): "The server could not start: \(reason)"
        }
    }
}

extension ConnectorSocketServer {
    public func start(reportingPort port: Int) throws(ConnectorStartError) -> ConnectorListening {
        do {
            return try start()
        } catch {
            throw ConnectorStartError(error, port: port)
        }
    }
}
