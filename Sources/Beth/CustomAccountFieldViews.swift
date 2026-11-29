import BethCore
import SwiftUI

struct CustomFieldMessage: View {
    let issues: [CustomDraftField: String]
    let field: CustomDraftField

    var body: some View {
        if let text = issues[field] {
            Text(text)
                .font(.callout)
                .foregroundStyle(.red)
        }
    }
}

struct CustomServiceFields: View {
    @Binding var draft: CustomAccountDraft
    let issues: [CustomDraftField: String]
    let hasStoredToken: Bool

    var body: some View {
        Section("Service") {
            TextField("Base URL", text: $draft.baseUrl, prompt: Text("https://api.example.com"))
                .autocorrectionDisabled()
            CustomFieldMessage(issues: issues, field: .baseUrl)
            Picker("Authentication", selection: $draft.authChoice) {
                Text("Bearer token in Authorization").tag(CustomAuthChoice.bearer)
                Text("Custom header").tag(CustomAuthChoice.header)
            }
            if draft.authChoice == .header {
                TextField("Header name", text: $draft.headerName, prompt: Text("X-Api-Key"))
                    .autocorrectionDisabled()
                CustomFieldMessage(issues: issues, field: .headerName)
            }
            SecureField("Token", text: $draft.token, prompt: Text(hasStoredToken ? "Saved, leave empty to keep" : "Token"))
            CustomFieldMessage(issues: issues, field: .token)
            Text("The token is stored in the Keychain. The test sends a GET request to the base URL.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

struct CustomMcpStdioFields: View {
    @Binding var draft: CustomAccountDraft
    let issues: [CustomDraftField: String]

    var body: some View {
        Section("Command") {
            TextField("Command", text: $draft.command, prompt: Text("npx or /usr/local/bin/server"))
                .autocorrectionDisabled()
            CustomFieldMessage(issues: issues, field: .command)
        }
        CustomEntryListEditor(
            title: "Arguments", nameLabel: "Argument", entries: $draft.argumentEntries, issues: issues,
            warnings: draft.secretWarnings, showsName: false)
        CustomEntryListEditor(
            title: "Environment variables", nameLabel: "Name", entries: $draft.environment, issues: issues, warnings: draft.secretWarnings)
    }
}

struct CustomMcpHttpFields: View {
    @Binding var draft: CustomAccountDraft
    let issues: [CustomDraftField: String]

    var body: some View {
        Section("Server") {
            TextField("URL", text: $draft.url, prompt: Text("https://mcp.example.com/mcp"))
                .autocorrectionDisabled()
            CustomFieldMessage(issues: issues, field: .url)
        }
        CustomEntryListEditor(title: "Headers", nameLabel: "Header", entries: $draft.headers, issues: issues, warnings: draft.secretWarnings)
    }
}
