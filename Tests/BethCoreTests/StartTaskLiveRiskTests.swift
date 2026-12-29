import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct StartTaskLiveRiskTests {
    @Test func theSheetBlocksARepositoryWhoseSettingsBecameRisky() async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        try await workspace.commit("Base", file: "file.txt", text: "a\n", in: path)
        let stale = await workspace.repositoryModel(at: path)
        try await workspace.git(["config", "core.sshCommand", "/bin/false"], in: path)
        let item = WorkItem(
            source: .github, kind: .issue, identifier: "#1", title: "Fix export",
            url: URL(string: "https://example.com/1") ?? URL(fileURLWithPath: "/"))
        let runner = StartTaskRunnerDependencies(
            git: workspace.service, queries: workspace.queries, startTimer: { _ in .skipped }, markStarted: { _ in .skipped })
        let model = StartTaskModel(
            item: item, environment: StartTaskEnvironment(repositories: [stale], settings: StartTaskSettings(), runner: runner))
        await model.load()
        await model.selectRepository(path: path)
        #expect(
            model.plan?.blockers == [
                .repositoryUnavailable("This repository's git settings changed and can run a program. Refresh Projects and approve it first.")
            ])
        #expect(!model.canStart)
    }
}
