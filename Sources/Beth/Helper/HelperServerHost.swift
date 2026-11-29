import BethCore
import Foundation

@MainActor
final class HelperServerHost {
    private var server: HelperSocketServer?
    private(set) var isRunning = false

    func start(responder: AppHelperResponder) {
        guard server == nil else { return }
        let created = HelperSocketServer(socketPath: BethSupportPaths().helperSocket) { request in
            await HelperDispatcher.handle(request, responder: responder)
        }
        do {
            try created.start()
            server = created
            isRunning = true
        } catch {
            isRunning = false
        }
    }

    func stop() {
        server?.stop()
        server = nil
        isRunning = false
    }
}
