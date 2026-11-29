import AppKit
import AuthenticationServices
import BethCore

struct McpWebAuthPresenter: McpWebAuthPresenting {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        let runner = await McpWebAuthRunner()
        return try await withTaskCancellationHandler {
            try await runner.run(url: url, callbackScheme: callbackScheme)
        } onCancel: {
            Task { @MainActor in runner.cancel() }
        }
    }
}

@MainActor
private final class McpWebAuthRunner: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private var continuation: CheckedContinuation<URL, any Error>?
    private var isCancelled = false

    func run(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, any Error>) in
            guard !isCancelled else {
                continuation.resume(throwing: McpAuthError.cancelled)
                return
            }
            self.continuation = continuation
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(callbackScheme)) { [weak self] callbackUrl, error in
                Task { @MainActor in self?.finish(callbackUrl: callbackUrl, error: error) }
            }
            session.prefersEphemeralWebBrowserSession = true
            session.presentationContextProvider = self
            self.session = session
            if !session.start() {
                finish(callbackUrl: nil, error: McpAuthError.transport("The login page could not be shown."))
            }
        }
    }

    func cancel() {
        isCancelled = true
        session?.cancel()
        finish(callbackUrl: nil, error: McpAuthError.cancelled)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
    }

    private func finish(callbackUrl: URL?, error: (any Error)?) {
        guard let continuation else { return }
        self.continuation = nil
        session = nil
        if let callbackUrl {
            continuation.resume(returning: callbackUrl)
        } else if let authError = error as? ASWebAuthenticationSessionError, authError.code == .canceledLogin {
            continuation.resume(throwing: McpAuthError.cancelled)
        } else if let error {
            continuation.resume(throwing: error)
        } else {
            continuation.resume(throwing: McpAuthError.cancelled)
        }
    }
}
