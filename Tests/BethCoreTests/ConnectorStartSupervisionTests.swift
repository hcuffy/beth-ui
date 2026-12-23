import Testing

@testable import BethCore

@MainActor
struct ConnectorStartSupervisionTests {
    private let supervisor = makeSupervisor()

    private func makeServer(port: UInt16) -> ConnectorSocketServer {
        ConnectorSocketServer(port: port) { _ in ConnectorHttpResponse.empty(status: 204) }
    }

    @Test func aPortThatIsInUseFaultsTheConnectorWithThePortNumber() throws {
        let first = makeServer(port: 0)
        let listening = try first.start()
        defer { first.stop() }
        let second = makeServer(port: UInt16(listening.port))
        let started = supervisor.attempt(.connector) { try second.start(reportingPort: listening.port) }
        #expect(started == nil)
        #expect(supervisor.health(of: .connector).faultReport?.message == "Port \(listening.port) is already in use.")
    }

    @Test func aFreePortKeepsTheConnectorRunning() throws {
        let server = makeServer(port: 0)
        let listening = supervisor.attempt(.connector) { try server.start() }
        defer { server.stop() }
        #expect(listening != nil)
        #expect(supervisor.health(of: .connector) == .running)
    }

    @Test func aMissingKeychainTokenFaultsTheConnector() {
        supervisor.attempt(.connector) { throw ConnectorStartError.tokenNotSaved }
        #expect(supervisor.health(of: .connector).faultReport?.message == "The access token could not be saved to the Keychain.")
    }

    @Test func safeModeKeepsTheConnectorFromStarting() throws {
        let safe = makeSupervisor(isSafeModeRequested: true)
        let server = makeServer(port: 0)
        let listening = safe.attempt(.connector) { try server.start() }
        #expect(listening == nil)
        #expect(safe.health(of: .connector) == .paused(.safeMode))
    }
}
