import Foundation
import Testing

@testable import BethCore

struct AIResolveSafetyTests {
    private func input(_ lines: [String]) -> AIChunkInput {
        AIChunkInput(index: 0, base: [], ours: lines, theirs: ["theirs"], before: ["before"], after: ["after"])
    }

    @Test func secretLikePathsAreRefused() {
        for path in [".env", "config/.env.production", "deploy/server.pem", "id_rsa", "src/tokens.json"] {
            guard case .failure(let refusal) = AIResolveGuard.check(path: path, inputs: [input(["x"])]) else {
                Issue.record("\(path) was allowed")
                continue
            }
            #expect(refusal.message.contains(path))
        }
    }

    @Test func secretLikeContentIsRefusedInEveryPart() {
        let secret = "ghp_" + String(repeating: "a1B2c3D4", count: 5)
        let parts = [
            AIChunkInput(index: 0, base: [secret], ours: [], theirs: [], before: [], after: []),
            AIChunkInput(index: 0, base: [], ours: [secret], theirs: [], before: [], after: []),
            AIChunkInput(index: 0, base: [], ours: [], theirs: [secret], before: [], after: []),
            AIChunkInput(index: 0, base: [], ours: [], theirs: [], before: ["token = \(secret)"], after: []),
            AIChunkInput(index: 0, base: [], ours: [], theirs: [], before: [], after: ["key: \(secret)"]),
        ]
        for chunk in parts {
            guard case .failure(let refusal) = AIResolveGuard.check(path: "src/App.swift", inputs: [chunk]) else {
                Issue.record("secret was allowed")
                continue
            }
            #expect(refusal.message.contains("src/App.swift") && refusal.message.contains("looks like it contains a secret"))
        }
    }

    @Test func cleanChunksReportFilesChunksAndLines() throws {
        let result = AIResolveGuard.check(path: "src/App.swift", inputs: [input(["a", "b"]), input(["c"])])
        let summary = try result.get()
        #expect(summary.files == ["src/App.swift"] && summary.chunkCount == 2)
        #expect(summary.lineCount == (2 + 1 + 1 + 1) + (1 + 1 + 1 + 1))
        #expect(summary.message.contains("src/App.swift") && summary.message.contains("2 conflict(s), 9 line(s)"))
    }

    @Test func contextIsCutToTwentyLinesOfTheSameFile() throws {
        let base = (0..<100).map { "line \($0)" }
        var ours = base
        ours[50] = "ours"
        var theirs = base
        theirs[50] = "theirs"
        let session = MergeSession(
            base: base.joined(separator: "\n") + "\n", ours: ours.joined(separator: "\n") + "\n", theirs: theirs.joined(separator: "\n") + "\n")
        let chunk = try #require(AIResolvePrompt.inputs(from: session).first)
        #expect(chunk.before.count == AIResolvePrompt.contextLines && chunk.after.count == AIResolvePrompt.contextLines)
        #expect(chunk.before.last == "line 49" && chunk.after.first == "line 51")
        #expect((chunk.before + chunk.after).allSatisfy { $0.hasPrefix("line ") })
    }

    @MainActor
    @Test func settingsVersionTurnsAiResolveOffOnceForExistingUsers() throws {
        let suite = "beth.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppSettings.aiResolveEnabledKey)
        #expect(!AppSettings(userDefaults: defaults).aiResolveEnabled)
        #expect(defaults.integer(forKey: AppSettings.settingsVersionKey) == AppSettings.currentSettingsVersion)
        defaults.set(true, forKey: AppSettings.aiResolveEnabledKey)
        #expect(AppSettings(userDefaults: defaults).aiResolveEnabled)
    }
}
