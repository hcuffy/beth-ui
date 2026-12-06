import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct InsightGitRealRepositoryTests {
    @Test func realGitHistoryProducesFixupInsight() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let repository = workspace.directory("repo")
        try FileManager.default.createDirectory(atPath: repository, withIntermediateDirectories: true)
        try await workspace.git(["init", "-q"], in: repository)
        for index in 0..<3 {
            try "v\(index)".write(toFile: repository + "/My File.txt", atomically: true, encoding: .utf8)
            try await workspace.git(["add", "."], in: repository)
            try await workspace.git(["commit", "-q", "-m", "Fix lint \(index)"], in: repository)
        }
        let scanner = InsightScanner(
            fileSystem: RealInsightFileSystem(),
            sources: [InsightGitSource(runner: IsolatedGitRunner(timeout: 30), approvals: NoRepositoryApprovals())],
            clock: { Date() })
        let request = InsightScanRequest(
            roots: [workspace.root.path], sources: InsightSourceSelection(skills: false, sessions: false, git: true, apps: false))
        let result = await scanner.scan(request: request)
        let insight = try #require(result.insights.first { $0.kind == .automateStep })
        #expect(insight.evidence.count == 3)
        #expect(result.skippedRepositoryCount == 0)
    }

    @Test func nonAsciiFileNamesStayReadable() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let repository = workspace.directory("repo")
        try FileManager.default.createDirectory(atPath: repository, withIntermediateDirectories: true)
        try await workspace.git(["init", "-q"], in: repository)
        for index in 0..<3 {
            try "v\(index)".write(toFile: repository + "/Änderung ä.txt", atomically: true, encoding: .utf8)
            try await workspace.git(["add", "."], in: repository)
            try await workspace.git(["commit", "-q", "-m", "Fix umlaut \(index)"], in: repository)
        }
        let scanner = InsightScanner(
            fileSystem: RealInsightFileSystem(),
            sources: [InsightGitSource(runner: IsolatedGitRunner(timeout: 30), approvals: NoRepositoryApprovals())],
            clock: { Date() })
        let request = InsightScanRequest(
            roots: [workspace.root.path], sources: InsightSourceSelection(skills: false, sessions: false, git: true, apps: false))
        let result = await scanner.scan(request: request)
        let insight = try #require(result.insights.first { $0.signalKey.hasPrefix("fix-file") })
        let texts = [insight.signalKey, insight.title] + insight.evidence.examples
        #expect(texts.contains { $0.contains("Änderung ä.txt") })
        #expect(texts.allSatisfy { !$0.contains("\\303") })
    }
}
