import Foundation
import Observation

public struct ProjectSplit: Sendable, Equatable {
    public let counted: [GitRepository]
    public let ignored: [GitRepository]
}

@MainActor
@Observable
public final class IgnoredProjectSettings {
    private static let pathsKey = "ignoredProjectPaths"

    @ObservationIgnored private let userDefaults: UserDefaults
    private var paths: Set<String>

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        paths = Set(userDefaults.stringArray(forKey: Self.pathsKey) ?? [])
    }

    public func isIgnored(_ path: String) -> Bool {
        paths.contains(path)
    }

    public func toggle(_ path: String) {
        paths.formSymmetricDifference([path])
        userDefaults.set(paths.sorted(), forKey: Self.pathsKey)
    }

    public func split(_ repositories: [GitRepository]) -> ProjectSplit {
        ProjectSplit(
            counted: repositories.filter { !isIgnored($0.path) },
            ignored: repositories.filter { isIgnored($0.path) })
    }
}
