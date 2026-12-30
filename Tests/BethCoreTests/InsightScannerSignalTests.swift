import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct InsightScannerSignalTests {
    private func scan(_ home: InsightFixtureHome, request: InsightScanRequest = makeInsightRequest()) async -> InsightScanResult {
        await InsightScanner(homeDirectory: home.path).scan(request: request)
    }

    @Test func nineSimilarPromptsMakeOneCreateSkill() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        var lines = (1...9).map {
            InsightLine.prompt("Please review the pull request and summarize the risks for ticket \($0)", at: home.hoursAgo(Double($0) * 10))
        }
        lines.append(InsightLine.prompt("What is the weather like in a faraway place today", at: home.hoursAgo(5)))
        try home.addSession(lines: lines)
        let result = await scan(home)
        let created = result.insights.filter { $0.kind == .createSkill }
        #expect(created.count == 1)
        #expect(created.first?.evidence.count == 9)
        #expect(created.first?.estimatedMinutesPerWeek == 27)
        #expect(result.occurrences[try #require(created.first?.signalKey)]?.count == 9)
    }

    @Test func unusedSkillWithSessionsReadGivesRemoveSkill() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "deploy-helper", description: "Deploys things", daysOld: 40)
        try home.addSession(lines: [InsightLine.prompt("Just one ordinary question here", at: home.hoursAgo(2))])
        let result = await scan(home)
        let removals = result.insights.filter { $0.kind == .removeSkill }
        #expect(removals.count == 1)
        #expect(removals.first?.estimatedMinutesPerWeek == nil)
    }

    @Test func noSessionsMeansNoRemoveSkill() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "deploy-helper")
        #expect(await scan(home).insights.isEmpty)
        try home.addSession(lines: [InsightLine.prompt("Another ordinary question here", at: home.hoursAgo(2))])
        #expect(await scan(home, request: makeInsightRequest(sessions: false)).insights.isEmpty)
    }

    @Test func aSkillCreatedInTheLast30DaysIsNotCalledUnused() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "deploy-helper", daysOld: 2)
        try home.addSession(lines: [InsightLine.prompt("Just one ordinary question here", at: home.hoursAgo(2))])
        #expect(await scan(home).insights.filter { $0.kind == .removeSkill }.isEmpty)
    }

    @Test func usedSkillIsNotRemoved() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "release")
        try home.addSession(lines: [InsightLine.skillUse("release", at: home.hoursAgo(3))])
        #expect(await scan(home).insights.filter { $0.kind == .removeSkill }.isEmpty)
    }

    @Test func correctedInvocationsGiveAdjustSkill() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "release")
        var lines: [String] = []
        for index in 1...3 {
            let at = home.hoursAgo(Double(index) * 30)
            lines.append(InsightLine.skillUse("release", at: at))
            lines.append(InsightLine.prompt("No, use the other branch instead", at: at + 60))
        }
        try home.addSession(lines: lines)
        let adjustments = await scan(home).insights.filter { $0.kind == .adjustSkill }
        #expect(adjustments.count == 1)
        #expect(adjustments.first?.evidence.count == 3)
        #expect(adjustments.first?.estimatedMinutesPerWeek == 1)
    }

    @Test func overlappingSkillsGiveAdjustSkill() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        try home.addSkill(name: "code-review", description: "Review code changes")
        try home.addSkill(name: "review-code", description: "Review code changes")
        try home.addSession(lines: [
            InsightLine.skillUse("code-review", at: home.hoursAgo(1)), InsightLine.skillUse("review-code", at: home.hoursAgo(1)),
        ])
        let adjustments = await scan(home).insights.filter { $0.kind == .adjustSkill }
        #expect(adjustments.count == 1)
        #expect(adjustments.first?.title.hasPrefix("Merge or split") == true)
        #expect(adjustments.first?.estimatedMinutesPerWeek == nil)
    }

    @Test func recurringMakeFailureStepGivesFixRecurringFailure() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        var lines: [String] = []
        for index in 1...3 {
            lines += InsightLine.failedCommand(
                "make check", output: "swift format lint\nmake: *** [lint] Error 2", at: home.hoursAgo(Double(index) * 20))
        }
        try home.addSession(lines: lines)
        let failures = await scan(home).insights.filter { $0.kind == .fixRecurringFailure }
        #expect(failures.count == 1)
        #expect(failures.first?.evidence.count == 3)
        #expect(failures.first?.signalKey == "failure: make check | lint")
        #expect(failures.first?.estimatedMinutesPerWeek == 15)
    }

    @Test func sameErrorRepeatedInOneSessionGivesFixRecurringFailure() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        var lines: [String] = []
        for index in 1...5 {
            let id = "read-\(index)"
            lines.append(InsightLine.toolUse(name: "Read", id: id, input: ["file_path": "a.swift"], at: home.hoursAgo(2)))
            lines.append(
                InsightLine.result(id: id, text: "error: cannot find 'Widget' in scope at line \(index * 10)", isError: true, at: home.hoursAgo(2)))
        }
        try home.addSession(lines: lines)
        let failures = await scan(home).insights.filter { $0.kind == .fixRecurringFailure }
        #expect(failures.count == 1)
        #expect(failures.first?.evidence.count == 5)
    }

    @Test func belowThresholdMakesNothing() async throws {
        let home = InsightFixtureHome()
        defer { home.remove() }
        var lines = (1...4).map {
            InsightLine.prompt("Please review the pull request and summarize the risks for ticket \($0)", at: home.hoursAgo(Double($0)))
        }
        lines += InsightLine.failedCommand("make check", output: "make: *** [lint] Error 2", at: home.hoursAgo(1))
        try home.addSession(lines: lines)
        #expect(await scan(home).insights.isEmpty)
    }
}
