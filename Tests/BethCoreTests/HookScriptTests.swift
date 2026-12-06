import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
struct HookScriptTests {
    private func run(input: String, support: String) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [BethSupportPaths(directory: support).hookScript]
        process.environment = ["BETH_SUPPORT_DIR": support, "PATH": "/usr/bin:/bin"]
        let pipe = Pipe()
        process.standardInput = pipe
        try process.run()
        pipe.fileHandleForWriting.write(Data(input.utf8))
        try pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test func installWritesOwnerOnlyScript() throws {
        let paths = BethSupportPaths(directory: SessionFixtures.makeTemporaryDirectory() + "/Beth")
        try HookScript.install(at: paths)
        let script = (try FileManager.default.attributesOfItem(atPath: paths.hookScript))[.posixPermissions] as? Int
        let directory = (try FileManager.default.attributesOfItem(atPath: paths.directory))[.posixPermissions] as? Int
        #expect(script == 0o700)
        #expect(directory == 0o700)
    }

    @Test func scriptAppendsOnlyAllowedFields() throws {
        let support = SessionFixtures.makeTemporaryDirectory() + "/Beth"
        let paths = BethSupportPaths(directory: support)
        try HookScript.install(at: paths)
        let payload = """
            {"hook_event_name":"Notification","session_id":"\(SessionFixtures.firstId)","notification_type":"permission_prompt","transcript_path":"/tmp/a b.jsonl","prompt":"SECRET PROMPT TEXT","cwd":"/work/secret"}
            """
        #expect(try run(input: payload, support: support) == 0)
        let text = try String(contentsOfFile: paths.events, encoding: .utf8)
        let fields = text.trimmingCharacters(in: .newlines).split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        #expect(fields.count == 5)
        #expect(fields[1] == "Notification")
        #expect(fields[2] == SessionFixtures.firstId)
        #expect(fields[3] == "permission_prompt")
        #expect(fields[4] == "/tmp/a b.jsonl")
        #expect(!text.contains("SECRET"))
        #expect(!text.contains("secret"))
        let mode = (try FileManager.default.attributesOfItem(atPath: paths.events))[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func scriptStripsControlCharactersAndAlwaysExitsZero() throws {
        let support = SessionFixtures.makeTemporaryDirectory() + "/Beth"
        try HookScript.install(at: BethSupportPaths(directory: support))
        let payload = "{\"hook_event_name\":\"Stop\\tX\\nY\",\"session_id\":\"\(SessionFixtures.firstId)\"}"
        #expect(try run(input: payload, support: support) == 0)
        #expect(try run(input: "not json at all", support: support) == 0)
        let text = try String(contentsOfFile: BethSupportPaths(directory: support).events, encoding: .utf8)
        let lines = text.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].split(separator: "\t", omittingEmptySubsequences: false).count == 5)
        #expect(lines[0].contains("StopXY"))
    }
}
