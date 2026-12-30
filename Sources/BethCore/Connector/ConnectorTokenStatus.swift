import Observation

@MainActor
@Observable
public final class ConnectorTokenStatus {
    public private(set) var hasToken = false

    @ObservationIgnored private let tokens: ConnectorTokenStore

    public init(tokens: ConnectorTokenStore) {
        self.tokens = tokens
    }

    public func refresh() {
        hasToken = tokens.current() != nil
    }
}
