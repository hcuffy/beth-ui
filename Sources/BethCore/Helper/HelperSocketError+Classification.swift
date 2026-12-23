extension HelperSocketError: ClassifiedError {
    public var failureKind: FailureKind { .permanent }

    public var message: String {
        switch self {
        case .pathTooLong: "The folder for the helper socket has too long a path."
        case .notASocket: "A file that is not a socket is in the place of the helper socket."
        case .alreadyRunning: "Another copy of Beth already answers on the helper socket."
        case .system(let reason): "The helper socket could not start: \(reason)"
        }
    }
}
