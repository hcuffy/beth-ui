import BethCore
import Foundation
import Testing

struct ProjectScannerDepthTests {
    private func makeTree(folders: [String], repositories: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("beth-depth-\(UUID().uuidString)")
        for folder in folders {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        for repository in repositories {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(repository).appendingPathComponent(".git"), withIntermediateDirectories: true)
        }
        return root
    }

    private func relativePaths(_ paths: [String], root: URL) -> [String] {
        let marker = "/" + root.lastPathComponent + "/"
        return paths.compactMap { $0.components(separatedBy: marker).last }
    }

    private func scan(_ root: URL, depth: Int, cap: Int = ProjectScanOptions.defaultDirectoryCap) -> [String] {
        let options = ProjectScanOptions(depth: depth, directoryCap: cap)
        let paths = ProjectScanner(runner: GitFixtures.healthyRunner()).repositoryPaths(in: root.path, options: options)
        return relativePaths(paths, root: root)
    }

    @Test func depthOneIgnoresNestedRepositories() throws {
        let root = try makeTree(folders: [], repositories: ["top", "group/nested"])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(scan(root, depth: 1) == ["top"])
        #expect(ProjectScanner(runner: GitFixtures.healthyRunner()).repositoryPaths(in: root.path).count == 1)
    }

    @Test func depthTwoFindsNestedRepository() throws {
        let root = try makeTree(folders: [], repositories: ["top", "org/api", "org/web", "deep/more/tool"])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(scan(root, depth: 2) == ["org/api", "org/web", "top"])
        #expect(scan(root, depth: 3) == ["deep/more/tool", "org/api", "org/web", "top"])
    }

    @Test func stopsDescendingIntoRepository() throws {
        let root = try makeTree(folders: [], repositories: ["outer", "outer/packages/inner"])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(scan(root, depth: 3) == ["outer"])
    }

    @Test func skipsHiddenAndBuildFolders() throws {
        let root = try makeTree(
            folders: [],
            repositories: [
                "group/real", "node_modules/pkg", "group/node_modules/pkg", "Pods/lib", "build/out", "vendor/dep", ".hidden/repo",
                "group/.cache/repo",
                "group/.build/repo",
            ])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(scan(root, depth: 3) == ["group/real"])
    }

    @Test func symlinkLoopTerminates() throws {
        let root = try makeTree(folders: ["group"], repositories: ["group/real"])
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("group/loop"), withDestinationURL: root)
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("group/self"), withDestinationURL: root.appendingPathComponent("group"))
        #expect(scan(root, depth: 3) == ["group/real"])
    }

    @Test func directoryCapStopsTheWalk() throws {
        let root = try makeTree(folders: [], repositories: ["a/one", "b/two", "c/three"])
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(scan(root, depth: 2, cap: 100) == ["a/one", "b/two", "c/three"])
        #expect(scan(root, depth: 2, cap: 2) == ["a/one"])
        #expect(scan(root, depth: 2, cap: 1).isEmpty)
    }

    @Test func scanReadsNestedRepositoriesAndDepthIsClamped() async throws {
        let root = try makeTree(folders: [], repositories: ["org/api"])
        defer { try? FileManager.default.removeItem(at: root) }
        let result = await ProjectScanner(runner: GitFixtures.healthyRunner()).scan(folderPath: root.path, options: ProjectScanOptions(depth: 9))
        #expect(result.repositories.map(\.name) == ["api"])
        #expect(ProjectScanOptions(depth: 9).depth == 3)
        #expect(ProjectScanOptions(depth: 0).depth == 1)
    }
}
