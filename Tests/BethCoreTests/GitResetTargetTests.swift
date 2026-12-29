import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct GitResetTargetTests {
    @Test(arguments: [1, 2])
    func loadingPicksTheParentOrTheOnlyCommit(commitCount: Int) async throws {
        let workspace = try GitTestWorkspace()
        defer { workspace.cleanup() }
        let path = try await workspace.makeRepository("work")
        for number in 1...commitCount {
            try await workspace.commit("Commit \(number)", file: "file.txt", text: "\(number)\n", in: path)
        }
        let model = GitResetModel(request: GitResetRequest(path: path, isHard: false), queries: workspace.queries, service: workspace.service)
        await model.load()
        let expected = try #require(model.commits.last)
        #expect(model.target == expected.hash)
    }
}
