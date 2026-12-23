import Foundation

@MainActor
public final class HelperServerHost {
    private let supervisor: FeatureSupervisor
    private let socketPath: String
    private var server: HelperSocketServer?
    private var handler: HelperSocketServer.Handler?
    public private(set) var isRunning = false

    public init(supervisor: FeatureSupervisor, socketPath: String = BethSupportPaths().helperSocket) {
        self.supervisor = supervisor
        self.socketPath = socketPath
        supervisor.addResumeHandler(for: .helper) { [weak self] in self?.launch() }
    }

    public func start(handler: @escaping HelperSocketServer.Handler) {
        self.handler = handler
        launch()
    }

    public func stop() {
        server?.stop()
        server = nil
        isRunning = false
    }

    private func launch() {
        guard server == nil, let handler else { return }
        let created = HelperSocketServer(socketPath: socketPath, handler: handler)
        isRunning =
            supervisor.attempt(.helper) {
                try created.start()
                server = created
            } != nil
    }
}
