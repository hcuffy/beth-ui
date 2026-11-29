import Foundation

public struct ProjectScanResult: Sendable, Equatable {
    public let repositories: [GitRepository]
    public let gitDirectories: [String: String]
}

public struct ProjectScanner: Sendable {
    public static let defaultConcurrencyLimit = 6

    private let reader: GitRepositoryReader
    private let concurrencyLimit: Int

    public init(
        runner: any CommandRunner,
        approvals: any RepositoryApprovals = NoRepositoryApprovals(),
        concurrencyLimit: Int = ProjectScanner.defaultConcurrencyLimit
    ) {
        self.reader = GitRepositoryReader(runner: runner, approvals: approvals)
        self.concurrencyLimit = max(1, concurrencyLimit)
    }

    public func approve(path: String) async {
        await reader.approve(path: path)
    }

    public func revoke(path: String) {
        reader.revoke(path: path)
    }

    public func repositoryPaths(in folderPath: String) -> [String] {
        let folderUrl = URL(fileURLWithPath: folderPath)
        let entries = (try? FileManager.default.contentsOfDirectory(at: folderUrl, includingPropertiesForKeys: nil)) ?? []
        return entries.filter(Self.isRepository).map(\.path).sorted()
    }

    public func scan(folderPath: String) async -> ProjectScanResult {
        let paths = repositoryPaths(in: folderPath)
        var repositories: [GitRepository] = []
        await withTaskGroup(of: GitRepository.self) { group in
            var iterator = paths.makeIterator()
            for _ in 0..<concurrencyLimit {
                guard let path = iterator.next() else { break }
                group.addTask { await reader.read(path: path) }
            }
            while let repository = await group.next() {
                repositories.append(repository)
                guard !Task.isCancelled else {
                    group.cancelAll()
                    continue
                }
                if let path = iterator.next() {
                    group.addTask { await reader.read(path: path) }
                }
            }
        }
        return ProjectScanResult(repositories: Self.sortedByName(repositories), gitDirectories: Self.gitDirectories(for: paths))
    }

    public func scanRepository(at path: String) async -> GitRepository {
        await reader.read(path: path)
    }

    public static func sortedByName(_ repositories: [GitRepository]) -> [GitRepository] {
        repositories.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func gitDirectories(for repositoryPaths: [String]) -> [String: String] {
        var result: [String: String] = [:]
        for path in repositoryPaths {
            if let gitDirectory = gitDirectory(forRepositoryAt: path) {
                result[gitDirectory] = path
            }
        }
        return result
    }

    static func gitDirectory(forRepositoryAt path: String) -> String? {
        let marker = URL(fileURLWithPath: path).appendingPathComponent(".git")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: marker.path, isDirectory: &isDirectory) else { return nil }
        if isDirectory.boolValue {
            return marker.path
        }
        guard let contents = try? String(contentsOf: marker, encoding: .utf8), contents.hasPrefix("gitdir:") else { return nil }
        let target = contents.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return nil }
        return URL(fileURLWithPath: target, relativeTo: URL(fileURLWithPath: path, isDirectory: true)).standardizedFileURL.path
    }

    private static func isRepository(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        guard !name.hasPrefix(".") else {
            return false
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        return FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path)
    }
}
