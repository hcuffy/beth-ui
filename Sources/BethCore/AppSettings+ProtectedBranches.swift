import Foundation

extension AppSettings {
    @discardableResult
    public func addProtectedBranch(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GitRefValidator.isValidBranchName(trimmed), !protectedBranches.contains(trimmed) else { return false }
        protectedBranches.append(trimmed)
        return true
    }

    public func removeProtectedBranch(_ name: String) {
        protectedBranches.removeAll { $0 == name }
    }

    public func resetProtectedBranches() {
        protectedBranches = GitPushPolicy.defaultProtectedBranches
    }
}
