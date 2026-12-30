import Observation
import Synchronization
import Testing

@testable import BethCore

@MainActor
struct ConnectorTokenStatusTests {
    @Test func theFirstTokenTellsAnObservingViewToRedraw() throws {
        let tokens = ConnectorTokenStore(secretStore: InMemorySecretStore())
        let status = ConnectorTokenStatus(tokens: tokens)
        status.refresh()
        #expect(!status.hasToken)
        let changes = Mutex(0)
        withObservationTracking {
            _ = status.hasToken
        } onChange: {
            changes.withLock { $0 += 1 }
        }
        _ = try tokens.ensure()
        status.refresh()
        #expect(changes.withLock { $0 } == 1)
        #expect(status.hasToken)
    }
}
