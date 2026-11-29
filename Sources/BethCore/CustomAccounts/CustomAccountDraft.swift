import Foundation

public enum CustomDraftKind: String, CaseIterable, Identifiable, Sendable {
    case service
    case mcpStdio
    case mcpHttp

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .service: "Custom service"
        case .mcpStdio: "MCP server (stdio)"
        case .mcpHttp: "MCP server (Streamable HTTP)"
        }
    }
}

public enum CustomAuthChoice: String, CaseIterable, Identifiable, Sendable {
    case bearer
    case header

    public var id: String { rawValue }
}

public enum CustomDraftField: Hashable, Sendable {
    case name
    case baseUrl
    case headerName
    case token
    case command
    case url
    case entry(UUID)
}

public struct CustomDraftEntry: Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name = ""
    public var value = ""
    public var isSecret = false
    public var existingReference: String?

    public init() {}

    public init(argument: CustomArgument) {
        switch argument {
        case .plain(let plain):
            value = plain
        case .secret(let reference):
            isSecret = true
            existingReference = reference
        }
    }

    public init(value: String) {
        self.value = value
    }

    public init(entry: CustomEntry) {
        name = entry.name
        switch entry.value {
        case .plain(let plain):
            value = plain
        case .secret(let reference):
            isSecret = true
            existingReference = reference
        }
    }
}

public struct CustomAccountDraft: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: CustomDraftKind
    public var name = ""
    public var baseUrl = ""
    public var authChoice = CustomAuthChoice.bearer
    public var headerName = ""
    public var token = ""
    public var existingTokenReference: String?
    public var command = ""
    public var argumentEntries: [CustomDraftEntry] = []
    public var environment: [CustomDraftEntry] = []
    public var url = ""
    public var headers: [CustomDraftEntry] = []
    public var isEnabled = true

    public init(kind: CustomDraftKind, id: UUID = UUID()) {
        self.kind = kind
        self.id = id
    }

    public init(account: CustomAccount) {
        id = account.id
        name = account.name
        switch account.kind {
        case .service(let config):
            kind = .service
            baseUrl = config.baseUrl
            existingTokenReference = config.tokenReference
            switch config.authStyle {
            case .bearer: authChoice = .bearer
            case .header(let headerName):
                authChoice = .header
                self.headerName = headerName
            }
        case .mcp(let config):
            isEnabled = config.isEnabled
            switch config.transport {
            case .stdio(let command, let arguments, let environment):
                kind = .mcpStdio
                self.command = command
                argumentEntries = arguments.map(CustomDraftEntry.init(argument:))
                self.environment = environment.map(CustomDraftEntry.init(entry:))
            case .http(let url, let headers):
                kind = .mcpHttp
                self.url = url
                self.headers = headers.map(CustomDraftEntry.init(entry:))
            }
        }
    }

    public var isValid: Bool {
        issues.isEmpty && secretWarnings.isEmpty
    }

    public var issues: [CustomDraftField: String] {
        var found: [CustomDraftField: String] = [:]
        found[.name] = CustomAccountValidator.nameMessage(name)
        switch kind {
        case .service:
            found[.baseUrl] = CustomAccountValidator.urlMessage(baseUrl)
            if authChoice == .header { found[.headerName] = CustomAccountValidator.headerNameMessage(headerName) }
            if token.isEmpty && existingTokenReference == nil { found[.token] = "Enter a token." }
        case .mcpStdio:
            found[.command] = CustomAccountValidator.commandMessage(command)
            for entry in argumentEntries where entry.isSecret && entry.value.isEmpty && entry.existingReference == nil {
                found[.entry(entry.id)] = "Enter a value."
            }
            found.merge(entryIssues(environment, validateName: CustomAccountValidator.environmentNameMessage)) { first, _ in first }
        case .mcpHttp:
            found[.url] = CustomAccountValidator.urlMessage(url)
            found.merge(entryIssues(headers, validateName: CustomAccountValidator.headerNameMessage)) { first, _ in first }
        }
        return found.compactMapValues { $0 }
    }

    private func entryIssues(_ entries: [CustomDraftEntry], validateName: (String) -> String?) -> [CustomDraftField: String] {
        var found: [CustomDraftField: String] = [:]
        var seen = Set<String>()
        for entry in entries {
            if let message = validateName(entry.name) {
                found[.entry(entry.id)] = message
            } else if !seen.insert(entry.name.lowercased()).inserted {
                found[.entry(entry.id)] = "This name is used twice."
            } else if entry.isSecret && entry.value.isEmpty && entry.existingReference == nil {
                found[.entry(entry.id)] = "Enter a value."
            }
        }
        return found
    }
}
