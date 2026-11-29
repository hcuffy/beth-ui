import Foundation

public enum PluginRunnableKind: String, Sendable, Equatable {
    case pluginCommand
    case pluginSkill
    case standaloneSkill
}

public struct PluginRunnable: Sendable, Equatable, Identifiable {
    public let configPath: String
    public let kind: PluginRunnableKind
    public let name: String
    public let invocation: String
    public var description = ""
    public var argumentHint = ""

    public var id: String { configPath + "\u{1F}" + invocation }

    public init(configPath: String, kind: PluginRunnableKind, name: String, invocation: String) {
        self.configPath = configPath
        self.kind = kind
        self.name = name
        self.invocation = invocation
    }
}

public struct InstalledPlugin: Sendable, Equatable, Identifiable {
    public let name: String
    public let marketplace: String
    public var version: String
    public let scope: String
    public let installPath: String
    public var isEnabled = false
    public var description = ""
    public var commands: [PluginRunnable] = []
    public var skills: [PluginRunnable] = []
    public var agentCount = 0
    public var hookCount = 0
    public var hookNames: [String] = []
    public var mcpServerCount = 0

    public var id: String { pluginId }
    public var pluginId: String { name + "@" + marketplace }

    public init(name: String, marketplace: String, version: String, scope: String, installPath: String) {
        self.name = name
        self.marketplace = marketplace
        self.version = version
        self.scope = scope
        self.installPath = installPath
    }
}

public struct MarketplacePlugin: Sendable, Equatable, Identifiable {
    public let name: String
    public let marketplace: String
    public let description: String
    public let version: String

    public var id: String { pluginId }
    public var pluginId: String { name + "@" + marketplace }

    public init(name: String, marketplace: String, description: String, version: String) {
        self.name = name
        self.marketplace = marketplace
        self.description = description
        self.version = version
    }
}

public struct PluginFolderIndex: Sendable, Equatable, Identifiable {
    public let config: ConfigDirectory
    public var plugins: [InstalledPlugin] = []
    public var standaloneSkills: [PluginRunnable] = []
    public var marketplacePlugins: [MarketplacePlugin] = []
    public var errors: [String] = []

    public var id: String { config.path }

    public init(config: ConfigDirectory) {
        self.config = config
    }

    public var runnables: [PluginRunnable] {
        plugins.filter(\.isEnabled).flatMap { $0.commands + $0.skills } + standaloneSkills
    }
}

public enum PluginNaming {
    public static func isValidName(_ text: String) -> Bool {
        guard let first = text.unicodeScalars.first, text.count <= 100, isAlphanumeric(first) else { return false }
        return text.unicodeScalars.allSatisfy { isAlphanumeric($0) || "._-".unicodeScalars.contains($0) }
    }

    public static func isValidPluginId(_ text: String) -> Bool {
        let parts = text.split(separator: "@", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return false }
        return parts.allSatisfy { part in
            guard let first = part.unicodeScalars.first, isAlphanumeric(first) else { return false }
            return part.unicodeScalars.allSatisfy { isAlphanumeric($0) || "._-".unicodeScalars.contains($0) }
        }
    }

    private static func isAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        (scalar.value >= 48 && scalar.value <= 57) || (scalar.value >= 65 && scalar.value <= 90) || (scalar.value >= 97 && scalar.value <= 122)
    }
}
