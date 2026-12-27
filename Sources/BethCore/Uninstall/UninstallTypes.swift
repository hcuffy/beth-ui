import Foundation

public enum UninstallItemKind: String, Sendable, CaseIterable, Comparable {
    case claudeHooks
    case loginItem
    case commandLink
    case signingCertificate
    case privacyPermissions
    case applicationSupport
    case caches
    case httpStorages
    case savedApplicationState
    case preferences

    public static func < (left: UninstallItemKind, right: UninstallItemKind) -> Bool {
        let order = allCases
        return (order.firstIndex(of: left) ?? 0) < (order.firstIndex(of: right) ?? 0)
    }
}

public struct UninstallItem: Sendable, Equatable, Identifiable {
    public let kind: UninstallItemKind
    public let title: String
    public let detail: String
    public let paths: [String]

    public var id: String { kind.rawValue }

    public init(kind: UninstallItemKind, title: String, detail: String, paths: [String] = []) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.paths = paths
    }
}

public struct UninstallEnvironment: Sendable, Equatable {
    public let homeDirectory: String
    public let bundleIdentifier: String
    public let applicationPath: String?

    public init(homeDirectory: String, bundleIdentifier: String, applicationPath: String?) {
        self.homeDirectory = homeDirectory
        self.bundleIdentifier = bundleIdentifier
        self.applicationPath = applicationPath
    }

    public var supportPaths: BethSupportPaths {
        BethSupportPaths(directory: homeDirectory + "/Library/Application Support/Beth")
    }

    public var commandLinkPath: String { HelperInstaller.defaultLinkPath(home: homeDirectory) }
    public var cachesPath: String { homeDirectory + "/Library/Caches/" + bundleIdentifier }
    public var httpStoragesPath: String { homeDirectory + "/Library/HTTPStorages/" + bundleIdentifier }
    public var savedApplicationStatePath: String { homeDirectory + "/Library/Saved Application State/" + bundleIdentifier + ".savedState" }
    public var preferencesPath: String { homeDirectory + "/Library/Preferences/" + bundleIdentifier + ".plist" }
}

public enum UninstallSystemError: Error, Sendable, Equatable {
    case failed(String)

    public var message: String {
        switch self {
        case .failed(let text): text
        }
    }
}

public protocol UninstallSystem: Sendable {
    func isLoginItemEnabled() -> Bool
    func unregisterLoginItem() throws(UninstallSystemError)
    func hasSigningCertificate() -> Bool
    func removeSigningCertificate() throws(UninstallSystemError)
    func resetPrivacyPermissions(bundleIdentifier: String) async throws(UninstallSystemError)
    func removePreferences(bundleIdentifier: String)
    func moveToTrash(path: String) throws(UninstallSystemError)
}

public struct UninstallFailure: Sendable, Equatable {
    public let title: String
    public let message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

public struct UninstallReport: Sendable, Equatable {
    public var removed: [UninstallItemKind] = []
    public var kept: [String] = []
    public var failures: [UninstallFailure] = []
    public var movedApplicationToTrash = false
    public var isStopped = false

    public init() {}
}
