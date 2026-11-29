import Foundation

extension CustomAccountDraft {
    public func build() -> CustomAccountSubmission? {
        guard isValid else { return nil }
        var secrets: [String: String] = [:]
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let accountKind: CustomAccountKind
        switch kind {
        case .service:
            let reference = existingTokenReference ?? CustomAccountKeys.token(for: id)
            if !token.isEmpty { secrets[reference] = token }
            let style: CustomAuthStyle = authChoice == .bearer ? .bearer : .header(name: headerName)
            let trimmedUrl = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            accountKind = .service(CustomServiceConfig(baseUrl: trimmedUrl, authStyle: style, tokenReference: reference))
        case .mcpStdio:
            let entries = convert(environment, scope: "env", secrets: &secrets)
            let transport = McpTransportConfig.stdio(
                command: command.trimmingCharacters(in: .whitespacesAndNewlines),
                arguments: convertArguments(secrets: &secrets), environment: entries)
            accountKind = .mcp(CustomMcpConfig(isEnabled: isEnabled, transport: transport))
        case .mcpHttp:
            let entries = convert(headers, scope: "header", secrets: &secrets)
            let transport = McpTransportConfig.http(url: url.trimmingCharacters(in: .whitespacesAndNewlines), headers: entries)
            accountKind = .mcp(CustomMcpConfig(isEnabled: isEnabled, transport: transport))
        }
        return CustomAccountSubmission(account: CustomAccount(id: id, name: trimmedName, kind: accountKind), secrets: secrets)
    }

    private func convertArguments(secrets: inout [String: String]) -> [CustomArgument] {
        argumentEntries.compactMap { draft in
            guard draft.isSecret else { return draft.value.isEmpty ? nil : .plain(draft.value) }
            let reference = draft.existingReference ?? CustomAccountKeys.entry(for: id, scope: "arg", name: draft.id.uuidString.lowercased())
            if !draft.value.isEmpty { secrets[reference] = draft.value }
            return .secret(reference: reference)
        }
    }

    private func convert(_ drafts: [CustomDraftEntry], scope: String, secrets: inout [String: String]) -> [CustomEntry] {
        drafts.map { draft in
            guard draft.isSecret else {
                return CustomEntry(name: draft.name, value: .plain(value: draft.value))
            }
            let reference = draft.existingReference ?? CustomAccountKeys.entry(for: id, scope: scope, name: draft.name)
            if !draft.value.isEmpty { secrets[reference] = draft.value }
            return CustomEntry(name: draft.name, value: .secret(reference: reference))
        }
    }
}
