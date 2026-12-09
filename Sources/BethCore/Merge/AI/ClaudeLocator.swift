import Foundation

public struct ClaudeLocatorConfiguration: Sendable {
    public var homeDirectory: String = NSHomeDirectory()
    public var pathDirectories: [String] = []
    public var isExecutable: @Sendable (String) -> Bool = { path in
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && !isDirectory.boolValue
            && FileManager.default.isExecutableFile(atPath: path)
    }
    public var listDirectory: @Sendable (String) -> [String] = { path in
        (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
    }

    public init() {}
}

public struct ClaudeLocator: Sendable {
    public static let commandName = "claude"

    private let configuration: ClaudeLocatorConfiguration

    public init(configuration: ClaudeLocatorConfiguration = ClaudeLocatorConfiguration()) {
        self.configuration = configuration
    }

    public var fallbackDirectories: [String] {
        let home = configuration.homeDirectory
        let fixed = [
            home + "/.claude/local", home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.npm-global/bin", home + "/.bun/bin",
            home + "/.volta/bin", home + "/.asdf/shims", home + "/.local/share/mise/shims",
        ]
        return fixed + versionedDirectories(root: home + "/.nvm/versions/node", suffix: "/bin")
            + versionedDirectories(root: home + "/.local/share/fnm/node-versions", suffix: "/installation/bin")
            + versionedDirectories(root: home + "/Library/Application Support/fnm/node-versions", suffix: "/installation/bin")
    }

    public func locate() -> ClaudeLocation? {
        let directories = Self.unique(configuration.pathDirectories + fallbackDirectories)
        let name = Self.commandName
        guard let directory = directories.first(where: { configuration.isExecutable($0 + "/" + name) }) else { return nil }
        return ClaudeLocation(executable: directory + "/" + name, searchPath: directories.joined(separator: ":"))
    }

    public func searchPath(including directories: [String]) -> String {
        Self.unique(directories + fallbackDirectories).joined(separator: ":")
    }

    public static func locate() async -> ClaudeLocation? {
        let directories = await ExecutableSearchPath.shared.directories()
        var configuration = ClaudeLocatorConfiguration()
        configuration.pathDirectories = directories
        return ClaudeLocator(configuration: configuration).locate()
    }

    private func versionedDirectories(root: String, suffix: String) -> [String] {
        let names = configuration.listDirectory(root).sorted { $0.localizedStandardCompare($1) == .orderedDescending }
        return names.map { root + "/" + $0 + suffix }
    }

    private static func unique(_ directories: [String]) -> [String] {
        var seen = Set<String>()
        return directories.filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}

public struct ClaudeExecutableSource: Sendable {
    private let lookup: @Sendable () async -> ClaudeLocation?

    public init(lookup: @escaping @Sendable () async -> ClaudeLocation?) {
        self.lookup = lookup
    }

    public static let automatic = ClaudeExecutableSource { await ClaudeLocator.locate() }

    public static func fixed(_ executable: String?) -> ClaudeExecutableSource {
        ClaudeExecutableSource {
            guard let executable else { return nil }
            let environmentPath = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin").split(separator: ":").map(String.init)
            return ClaudeLocation(executable: executable, searchPath: ClaudeLocator().searchPath(including: environmentPath))
        }
    }

    public func location() async -> ClaudeLocation? {
        await lookup()
    }
}
