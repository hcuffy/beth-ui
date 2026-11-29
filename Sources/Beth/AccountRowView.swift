import BethCore
import SwiftUI

struct AccountRowView: View {
    let integration: Integration
    let secretStore: any SecretStore
    @State private var token = ""
    @State private var isSaved = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(integration.displayName, systemImage: integration.symbolName)
                    .font(.headline)
                Spacer()
                Label(isSaved ? "Saved" : "Not set", systemImage: isSaved ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.callout)
                    .foregroundStyle(isSaved ? .green : .secondary)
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
