import Foundation

public struct ImportedMcpServer: Equatable, Sendable {
    public var server: DiscoveredMcpServer
    public var accountId: UUID
    public var accountName: String
}

public enum McpKnownIntegrations {
    public static func integration(for server: DiscoveredMcpServer) -> Integration? {
        let needle = "tmetric"
        var texts = [server.name]
        if case .stdio(_, let arguments, _) = server.transport { texts += arguments }
        return texts.contains { $0.lowercased().contains(needle) } ? .tmetric : nil
    }
}

extension DiscoveredMcpServer {
    public func makeSubmission(id: UUID, name: String) -> CustomAccountSubmission? {
        let kind: CustomAccountKind
        switch transport {
        case .stdio(let command, let arguments, let environment):
            let plainArguments = CustomArgument.plainList(arguments)
            kind = .mcp(
                CustomMcpConfig(
                    isEnabled: true, transport: .stdio(command: command, arguments: plainArguments, environment: Self.entries(environment))))
        case .http(let url, let headers):
            kind = .mcp(CustomMcpConfig(isEnabled: true, transport: .http(url: url, headers: Self.entries(headers))))
        }
        let migration = CustomSecretMigration.migrate([CustomAccount(id: id, name: name, kind: kind)])
        guard let account = migration.accounts.first, CustomAccountDraft(account: account).isValid else { return nil }
        return CustomAccountSubmission(account: account, secrets: migration.secrets)
    }

    private static func entries(_ values: [DiscoveredValue]) -> [CustomEntry] {
        values.map { CustomEntry(name: $0.name, value: .plain(value: $0.value)) }
    }

    public static func uniqueName(for server: DiscoveredMcpServer, taken: Set<String>) -> String {
        let lowered = Set(taken.map { $0.lowercased() })
        if !lowered.contains(server.name.lowercased()) { return server.name }
        let source = server.primarySource?.label ?? "imported"
        let suffixed = "\(server.name) (\(source))"
        if !lowered.contains(suffixed.lowercased()) { return suffixed }
        var counter = 2
        while lowered.contains("\(suffixed) \(counter)".lowercased()) { counter += 1 }
        return "\(suffixed) \(counter)"
    }
}
