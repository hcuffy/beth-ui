import Foundation

public protocol RepositoryApprovals: Sendable {
    func isApproved(path: String, fingerprint: String) -> Bool
    func approve(path: String, fingerprint: String)
    func revoke(path: String)
}

public struct NoRepositoryApprovals: RepositoryApprovals {
    public init() {}

    public func isApproved(path: String, fingerprint: String) -> Bool { false }

    public func approve(path: String, fingerprint: String) {}

    public func revoke(path: String) {}
}

public struct UserDefaultsRepositoryApprovals: RepositoryApprovals {
    public static let defaultsKey = "approvedRepositories"

    private let suiteName: String?

    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    public func isApproved(path: String, fingerprint: String) -> Bool {
        approvals[GitChangeMatcher.normalized(path)] == fingerprint
    }

    public func approve(path: String, fingerprint: String) {
        var updated = approvals
        updated[GitChangeMatcher.normalized(path)] = fingerprint
        userDefaults.set(updated, forKey: Self.defaultsKey)
    }

    public func revoke(path: String) {
        var updated = approvals
        updated[GitChangeMatcher.normalized(path)] = nil
        userDefaults.set(updated, forKey: Self.defaultsKey)
    }

    private var userDefaults: UserDefaults {
        suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private var approvals: [String: String] {
        userDefaults.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:]
    }
}
