import Foundation
import Testing

@testable import BethCore

struct InsightToolCatalogTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func sourceInsight(group: InsightGitFixupGroup, examples: [String] = ["Fix lint"]) -> Insight {
        let input = InsightAnalysisInput(now: now, skills: nil, sessions: nil)
        let draft = InsightDraft(
            kind: .automateStep, key: InsightKeys.make("git-fixup", group.rawValue), title: group.title, count: 4, windowDays: 7, examples: examples)
        return input.insight(from: draft)
    }

    @Test func catalogStaysSmall() {
        #expect((3...6).contains(InsightToolCatalog.tools.count))
    }

    @Test func installedToolIsAddedToExamples() throws {
        let source = sourceInsight(group: .lint)
        let installed = InsightInstalledTools(formulae: ["swiftlint"])
        let combined = InsightToolCombiner.combine([source], installed: installed, now: now)
        #expect(combined.count == 1)
        #expect(combined[0].evidence.examples == ["Fix lint", "You have SwiftLint"])
    }

    @Test func fullExamplesKeepThreeAndTheNote() {
        let source = sourceInsight(group: .format, examples: ["a", "b", "c"])
        let installed = InsightInstalledTools(formulae: ["swiftformat"])
        let combined = InsightToolCombiner.combine([source], installed: installed, now: now)
        #expect(combined[0].evidence.examples == ["a", "b", "You have SwiftFormat"])
    }

    @Test func missingToolAddsRelatedInstallInsight() throws {
        let source = sourceInsight(group: .format)
        let combined = InsightToolCombiner.combine([source], installed: InsightInstalledTools(), now: now)
        #expect(combined.count == 2)
        #expect(combined[0] == source)
        let install = combined[1]
        #expect(install.kind == .installApp)
        #expect(install.relatedInsightId == source.id)
        #expect(install.title == "Install SwiftFormat")
        #expect(install.evidence.count == 4)
        #expect(install.estimatedMinutesPerWeek != nil)
    }

    @Test func insightsWithoutACategoryAreUntouched() {
        let input = InsightAnalysisInput(now: now, skills: nil, sessions: nil)
        let draft = InsightDraft(kind: .createSkill, key: "prompt: something", title: "Create", count: 5, windowDays: 7)
        let insight = input.insight(from: draft)
        #expect(InsightToolCombiner.combine([insight], installed: InsightInstalledTools(), now: now) == [insight])
    }

    @Test func sessionFailuresMapToTheFailureTool() {
        #expect(InsightToolCatalog.category(forSignalKey: "failure: make check | lint") == .recurringFailures)
        #expect(InsightToolCatalog.category(forSignalKey: "revert: commits") == nil)
    }

    @Test func scannerCombinesGitAndAppsOutput() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let factory = InsightGitRunnerFactory(now: now, commits: InsightGitLogText.repeated("Fix lint", times: 3))
        let apps = InsightAppsSource(folders: [], runner: FakeCommandRunner { _ in CommandResult(standardOutput: "") }, locateBrew: { nil })
        let scanner = InsightScanner(
            fileSystem: RealInsightFileSystem(), sources: [InsightGitSource(runner: factory.runner(), approvals: NoRepositoryApprovals()), apps],
            clock: { now })
        let result = await scanner.scan(request: root.request(apps: true))
        let install = try #require(result.insights.first { $0.kind == .installApp })
        let source = try #require(result.insights.first { $0.id == install.relatedInsightId })
        #expect(source.kind == .automateStep)
    }

    @Test func appsOffMeansNoInstallInsights() async throws {
        let root = InsightGitFixtureRoot()
        defer { root.remove() }
        try root.addRepository("app")
        let factory = InsightGitRunnerFactory(now: now, commits: InsightGitLogText.repeated("Fix lint", times: 3))
        let result = await makeGitScanner(runner: factory.runner(), now: now).scan(request: root.request())
        #expect(result.insights.count == 1)
    }
}
