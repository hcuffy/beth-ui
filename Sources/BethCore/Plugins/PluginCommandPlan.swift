import Foundation

public enum PluginAction: String, Sendable, Equatable, CaseIterable {
    case details
    case enable
    case disable
    case update
    case uninstall
    case install
    case configure

    public var isReadOnly: Bool { self == .details || self == .configure }
}

public enum PluginPlanError: Error, Equatable {
    case invalidPluginId
    case claudeNotFound

    public var message: String {
        switch self {
        case .invalidPluginId: "This plugin has a name Beth will not pass to the claude command."
        case .claudeNotFound: "The claude command was not found. Install Claude Code or add it to your PATH."
        }
    }
}

public struct PluginCommandPlan: Sendable, Equatable, Identifiable {
    public static let timeout: TimeInterval = 120
    public static let outputLimit = 64 * 1024
    public static let commandName = "claude"

    public let action: PluginAction
    public let pluginId: String
    public let config: ConfigDirectory

    public var id: String { config.path + "\u{1F}" + action.rawValue + "\u{1F}" + pluginId }

    public init(action: PluginAction, pluginId: String, config: ConfigDirectory) throws(PluginPlanError) {
        guard PluginNaming.isValidPluginId(pluginId) else { throw .invalidPluginId }
        self.action = action
        self.pluginId = pluginId
        self.config = config
    }

    public var arguments: [String] { ["plugin", action.rawValue, pluginId] }

    public var environment: [String: String] { config.isDefault ? [:] : [SessionResume.configEnvironmentName: config.path] }

    public var preview: String {
        let line = McpCommandLine.display(command: Self.commandName, arguments: arguments)
        guard let entry = environment.first else { return line }
        return McpCommandLine.display(command: "\(entry.key)=\(entry.value)", arguments: [String]()) + " " + line
    }

    public func request(executable: String, searchPath: String) -> CommandRequest {
        var request = CommandRequest(executable: executable, arguments: arguments)
        request.environmentOverrides = environment.merging(["PATH": searchPath]) { first, _ in first }
        return request
    }

    public static func cappedOutput(_ result: CommandResult) -> String {
        let combined = [result.standardOutput, result.standardError].filter { !$0.isEmpty }.joined(separator: "\n")
        let text = ControlCharacterSanitizer.sanitized(combined)
        guard text.utf8.count > outputLimit else { return text }
        return String(decoding: Array(text.utf8.prefix(outputLimit)), as: UTF8.self) + "\n[output cut at 64 KB]"
    }
}
