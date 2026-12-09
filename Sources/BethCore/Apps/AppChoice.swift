import Foundation

public protocol InstalledAppsProvider: Sendable {
    func applicationURL(bundleIdentifier: String) -> URL?
    func applicationExists(atPath path: String) -> Bool
}

public struct ResolvedApp: Sendable, Equatable, Identifiable {
    public let name: String
    public let url: URL
    public var id: String { url.path }

    public init(name: String, url: URL) {
        self.name = name
        self.url = url
    }
}

public enum AppChoice: Sendable, Equatable, Hashable {
    case auto
    case known(String)
    case custom(String)

    private static let knownPrefix = "bundle:"
    private static let customPrefix = "path:"

    public init(storageValue: String?) {
        guard let value = storageValue else {
            self = .auto
            return
        }
        if value.hasPrefix(Self.knownPrefix), value.count > Self.knownPrefix.count {
            self = .known(String(value.dropFirst(Self.knownPrefix.count)))
        } else if value.hasPrefix(Self.customPrefix), value.count > Self.customPrefix.count {
            self = .custom(String(value.dropFirst(Self.customPrefix.count)))
        } else {
            self = .auto
        }
    }

    public var storageValue: String? {
        switch self {
        case .auto: nil
        case .known(let bundleIdentifier): Self.knownPrefix + bundleIdentifier
        case .custom(let path): Self.customPrefix + path
        }
    }
}

public enum AppResolver {
    public static func installed(from candidates: [KnownApp], using provider: any InstalledAppsProvider) -> [ResolvedApp] {
        candidates.compactMap { candidate in
            provider.applicationURL(bundleIdentifier: candidate.bundleIdentifier).map { ResolvedApp(name: candidate.name, url: $0) }
        }
    }

    public static func resolve(_ choice: AppChoice, from candidates: [KnownApp], using provider: any InstalledAppsProvider) -> ResolvedApp? {
        switch choice {
        case .auto:
            break
        case .known(let bundleIdentifier):
            if let match = candidates.first(where: { $0.bundleIdentifier == bundleIdentifier }),
                let url = provider.applicationURL(bundleIdentifier: bundleIdentifier)
            {
                return ResolvedApp(name: match.name, url: url)
            }
        case .custom(let path):
            if provider.applicationExists(atPath: path) { return ResolvedApp(name: displayName(forPath: path), url: URL(fileURLWithPath: path)) }
        }
        return installed(from: candidates, using: provider).first
    }

    public static func displayName(forPath path: String) -> String {
        let name = URL(fileURLWithPath: path).lastPathComponent
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}

public struct JumpContext: Sendable, Equatable {
    public let hasPane: Bool
    public let terminal: ResolvedApp?
    public let isHerdrAvailable: Bool

    public init(hasPane: Bool, terminal: ResolvedApp?, isHerdrAvailable: Bool) {
        self.hasPane = hasPane
        self.terminal = terminal
        self.isHerdrAvailable = isHerdrAvailable
    }

    public var canJump: Bool {
        hasPane && terminal != nil && isHerdrAvailable
    }
}
