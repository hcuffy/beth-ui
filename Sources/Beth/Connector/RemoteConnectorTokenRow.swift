import AppKit
import BethCore
import SwiftUI

struct RemoteConnectorTokenRow: View {
    let host: ConnectorHost
    @State private var shownToken: String?
    @State private var isConfirmingRotate = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(shownToken ?? maskedText)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(2)
            HStack {
                Button(shownToken == nil ? "Show" : "Hide") { shownToken = shownToken == nil ? host.tokens.current() : nil }
                    .disabled(!hasToken)
                Button("Copy") { copy() }
                    .disabled(!hasToken)
                Button("Rotate…") { isConfirmingRotate = true }
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { host.tokenStatus.refresh() }
        .confirmationDialog("Rotate the access token?", isPresented: $isConfirmingRotate) {
            Button("Rotate", role: .destructive) { rotate() }
        } message: {
            Text("The remote client loses access until you paste the new token there.")
        }
    }

    private var hasToken: Bool { host.tokenStatus.hasToken }

    private var maskedText: String {
        hasToken ? String(repeating: "•", count: 24) : "A token is created the first time you turn the connector on."
    }

    private func copy() {
        guard let token = host.tokens.current() else {
            message = "There is no token yet."
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(token, forType: .string)
        message = "Copied."
    }

    private func rotate() {
        guard let token = host.rotateToken() else {
            message = "The token could not be saved to the Keychain."
            return
        }
        shownToken = shownToken == nil ? nil : token
        message = "New token created."
    }
}
