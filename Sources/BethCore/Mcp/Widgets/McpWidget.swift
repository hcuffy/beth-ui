import CryptoKit
import Foundation

public enum McpWidgetPlacement: String, Codable, CaseIterable, Hashable, Sendable {
    case inbox
    case menuBar

    public var title: String {
        switch self {
        case .inbox: "Inbox"
        case .menuBar: "Menu bar"
        }
    }
}

public struct McpScheduledRunApproval: Codable, Equatable, Sendable {
    public var serverId: UUID
    public var toolName: String
    public var argumentsHash: String

    public init?(serverId: UUID, toolName: String, arguments: [String: JsonValue]) {
        guard let hash = Self.canonicalHash(of: arguments) else { return nil }
        self.serverId = serverId
        self.toolName = toolName
        argumentsHash = hash
    }

    static func canonicalHash(of arguments: [String: JsonValue]) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(JsonValue.object(arguments)) else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public struct McpWidget: Codable, Equatable, Identifiable, Sendable {
    public static let refreshOptions = [1, 5, 15, 60]
    public static let defaultRefreshMinutes = 15

    public var id: UUID
    public var serverId: UUID
    public var toolName: String
    public var arguments: [String: JsonValue]
    public var title: String
    public var refreshMinutes: Int
    public var notifiesOnChange: Bool
    public var placements: Set<McpWidgetPlacement>
    public var scheduledRunApproval: McpScheduledRunApproval?

    public init(
        id: UUID = UUID(), serverId: UUID, toolName: String, arguments: [String: JsonValue], title: String,
        settings: McpWidgetSettings = McpWidgetSettings()
    ) {
        self.id = id
        self.serverId = serverId
        self.toolName = toolName
        self.arguments = arguments
        self.title = title
        refreshMinutes = settings.refreshMinutes
        notifiesOnChange = settings.notifiesOnChange
        placements = settings.placements
    }

    public var refreshInterval: TimeInterval { TimeInterval(refreshMinutes * 60) }

    public var currentRunApproval: McpScheduledRunApproval? {
        McpScheduledRunApproval(serverId: serverId, toolName: toolName, arguments: arguments)
    }

    public var isScheduledRunApproved: Bool {
        guard let current = currentRunApproval else { return false }
        return scheduledRunApproval == current
    }
}

public struct McpWidgetSettings: Equatable, Sendable {
    public var refreshMinutes: Int
    public var notifiesOnChange: Bool
    public var placements: Set<McpWidgetPlacement>

    public init(
        refreshMinutes: Int = McpWidget.defaultRefreshMinutes, notifiesOnChange: Bool = false,
        placements: Set<McpWidgetPlacement> = [.inbox]
    ) {
        self.refreshMinutes = refreshMinutes
        self.notifiesOnChange = notifiesOnChange
        self.placements = placements
    }
}

public enum McpWidgetState: Equatable, Sendable {
    case idle
    case loading
    case loaded(text: String, at: Date)
    case failed(message: String)
    case needsConfirmation
    case serverMissing
}

public enum McpWidgetError: Error, Equatable, Sendable {
    case storageUnavailable(String)
    case notReadOnly
    case secretLike(String)
    case noPlacement
    case unknownWidget
    case saveFailed(String)

    public var message: String {
        switch self {
        case .storageUnavailable(let reason): reason
        case .notReadOnly: "Only read-only tools can be pinned."
        case .secretLike(let field): "The argument \(field) looks like a secret. Arguments are stored on disk, so this tool cannot be pinned."
        case .noPlacement: "Pick at least one place for the widget."
        case .unknownWidget: "This widget no longer exists."
        case .saveFailed(let reason): "Could not save the widgets: \(reason)"
        }
    }
}

public enum McpWidgetEligibility: Equatable, Sendable {
    case allowed
    case notReadOnly
    case secretLike(field: String)

    public static func evaluate(tool: McpToolDescriptor, arguments: [String: JsonValue]) -> McpWidgetEligibility {
        guard McpToolRisk.classify(tool) == .readOnly else { return .notReadOnly }
        if let field = secretField(in: .object(arguments), name: nil) { return .secretLike(field: field) }
        return .allowed
    }

    public var helpText: String? {
        switch self {
        case .allowed: nil
        case .notReadOnly: "Only read-only tools can be pinned as widgets."
        case .secretLike(let field): "The argument \(field) looks like a secret and would be stored on disk."
        }
    }

    private static func secretField(in value: JsonValue, name: String?) -> String? {
        switch value {
        case .string(let text):
            if let name, SecretDetector.isSecretLikeName(name) { return name }
            return SecretDetector.isSecretLikeValue(text) || SecretDetector.containsSecretLikeValue(text) ? (name ?? "value") : nil
        case .object(let fields):
            for key in fields.keys.sorted() {
                if SecretDetector.isSecretLikeName(key) { return key }
                if let found = secretField(in: fields[key] ?? .null, name: key) { return found }
            }
            return nil
        case .array(let items):
            for item in items { if let found = secretField(in: item, name: name) { return found } }
            return nil
        default:
            return nil
        }
    }
}
