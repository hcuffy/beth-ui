import BethCore
import SwiftUI

struct AccountRowView: View {
    let integration: Integration
    let secretStore: any SecretStore
    let check: TokenCheckStatus?
    @State private var token = ""
    @State private var isSaved = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(integration.displayName, systemImage: integration.symbolName)
                    .font(.headline)
                Spacer()
                statusLabel
                    .font(.callout)
            }
            Text(integration.tokenHint)
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                SecureField("Token", text: $token)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                Button("Save") {
                    save()
                }
                .disabled(token.isEmpty)
                Button("Remove") {
                    remove()
                }
                .disabled(!isSaved)
            }
            if isSaved, case .failed(let message) = check {
                Text(verbatim: message)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .onAppear {
            isSaved = secretStore.hasToken(for: integration)
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch isSaved ? check : nil {
        case .checking:
            Label("Checking…", systemImage: "ellipsis.circle").foregroundStyle(.secondary)
        case .connected:
            Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Label("Not working", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        case .paused:
            Label("Saved, not checked: paused", systemImage: "pause.circle").foregroundStyle(.orange)
        case nil:
            Label(isSaved ? "Saved" : "Not set", systemImage: isSaved ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(isSaved ? .green : .secondary)
        }
    }

    private func save() {
        do {
            try secretStore.saveToken(token, for: integration)
            token = ""
            isSaved = true
            errorMessage = nil
        } catch {
            errorMessage = "Could not save the token (\(error))."
        }
    }

    private func remove() {
        do {
            try secretStore.deleteToken(for: integration)
            isSaved = false
            errorMessage = nil
        } catch {
            errorMessage = "Could not remove the token (\(error))."
        }
    }
}
