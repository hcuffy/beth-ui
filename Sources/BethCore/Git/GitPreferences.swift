import Foundation
import Observation

@MainActor
@Observable
public final class GitPreferences {
    static let branchNameTemplateKey = "gitBranchNameTemplate"
    static let remoteOverridesKey = "gitRemoteOverrides"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var branchNameTemplate: String {
        didSet { userDefaults.set(branchNameTemplate, forKey: Self.branchNameTemplateKey) }
    }

    public private(set) var remoteOverrides: [String: GitRemoteOverride]

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        branchNameTemplate = userDefaults.string(forKey: Self.branchNameTemplateKey) ?? BranchNameTemplate.defaultValue
        let stored = userDefaults.data(forKey: Self.remoteOverridesKey).flatMap {
            try? JSONDecoder().decode([String: GitRemoteOverride].self, from: $0)
        }
        remoteOverrides = stored ?? [:]
    }

    public var branchNameTemplateProblem: BranchNameTemplateError? {
        do {
            try BranchNameTemplate.validate(branchNameTemplate)
            return nil
        } catch {
            return error
        }
    }

    public var effectiveBranchNameTemplate: String {
        branchNameTemplateProblem == nil ? branchNameTemplate : BranchNameTemplate.defaultValue
    }

    public var branchNameExample: String? {
        BranchNameTemplate.example(for: branchNameTemplate)
    }

    public func resetBranchNameTemplate() {
        branchNameTemplate = BranchNameTemplate.defaultValue
    }

    public func remoteOverride(forRepository path: String) -> GitRemoteOverride? {
        remoteOverrides[path]
    }

    public func setRemoteOverride(_ override: GitRemoteOverride?, forRepository path: String) {
        let cleaned = override.map { GitRemoteOverride(remote: Self.clean($0.remote), defaultBranch: Self.clean($0.defaultBranch)) }
        if let cleaned, !cleaned.isEmpty {
            remoteOverrides[path] = cleaned
        } else {
            remoteOverrides[path] = nil
        }
        guard let data = try? JSONEncoder().encode(remoteOverrides) else { return }
        userDefaults.set(data, forKey: Self.remoteOverridesKey)
    }

    private static func clean(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
