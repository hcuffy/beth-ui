import BethCore
import Foundation
import Observation

enum ConnectorStatus: Equatable {
    case stopped
    case listening(ConnectorListening)
    case failed(String)

    var text: String {
        switch self {
        case .stopped: "Stopped"
        case .listening(let listening): "Listening on \(listening.address):\(listening.port)"
        case .failed(let message): "Error: \(message)"
        }
    }
}

@MainActor
@Observable
final class ConnectorHost {
    let settings: ConnectorSettings
    let log: ConnectorCallLog
    let gate: ConnectorApprovalGate
    let tokens: ConnectorTokenStore
    private(set) var status = ConnectorStatus.stopped

    @ObservationIgnored private var server: ConnectorSocketServer?
    @ObservationIgnored private var data: ConnectorDataSource?

    init(settings: ConnectorSettings, secretStore: any SecretStore) {
        self.settings = settings
        log = ConnectorCallLog()
        gate = ConnectorApprovalGate(notifier: ConnectorApprovalNotifier())
        tokens = ConnectorTokenStore(secretStore: secretStore)
    }

    func start(data: ConnectorDataSource) {
        self.data = data
        NotificationService.shared.delegate.setConnectorResponseHandler { [gate] response in
            gate.resolve(id: response.id, approved: response.isApproved)
        }
        apply()
    }

    func apply() {
        guard let data else { return }
        guard settings.isEnabled else {
            stopServer()
            return
        }
        Task { _ = await NotificationService.shared.requestAuthorization() }
        if case .listening(let listening) = status, listening.port == settings.port { return }
        stopServer()
        launch(data: data)
    }

    func shutdown() async {
        stopServer()
        gate.rejectAll()
        await log.flush()
    }

    func rotateToken() -> String? {
        try? tokens.rotate()
    }

    private func launch(data: ConnectorDataSource) {
        guard (try? tokens.ensure()) != nil else {
            status = .failed("The access token could not be saved to the Keychain.")
            return
        }
        let gateway = makeGateway(data: data)
        let created = ConnectorSocketServer(port: UInt16(settings.port), admits: gateway.admitsHeaders) { request in await gateway.handle(request) }
        do {
            status = .listening(try created.start())
            server = created
        } catch ConnectorServerError.portInUse {
            status = .failed("Port \(settings.port) is already in use.")
        } catch {
            status = .failed("The server could not start.")
        }
    }

    private func makeGateway(data: ConnectorDataSource) -> ConnectorGateway {
        let tokens = tokens
        let settings = settings
        let log = log
        return ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { tokens.current() },
                config: { await MainActor.run { settings.runtimeConfig } },
                tools: ConnectorToolRunner(data: data),
                log: { tool, outcome in await MainActor.run { log.record(tool: tool, outcome: outcome) } }))
    }

    private func stopServer() {
        server?.stop()
        server = nil
        status = .stopped
    }
}
