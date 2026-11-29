import Foundation
import Testing

@testable import BethCore

struct HelperCLITests {
    private let missing = "/tmp/bt-none-\(UUID().uuidString.prefix(8))/beth.sock"

    @Test func helpAndNoArgumentsPrintUsageWithoutConnecting() {
        for arguments in [[], ["help"], ["--help"]] {
            let result = HelperCLI.run(arguments: arguments, socketPath: missing)
            #expect(result.exitCode == 0)
            #expect(result.standardOutput.first == "Usage: beth <command> [arguments]")
        }
    }

    @Test func jumpAndOpenJoinWordsIntoOneArgument() {
        #expect(HelperCLI.request(from: ["jump", "my", "project"]) == HelperRequest(command: "jump", arguments: ["my project"]))
        #expect(HelperCLI.request(from: ["open", "beth"]) == HelperRequest(command: "open", arguments: ["beth"]))
        #expect(HelperCLI.request(from: ["timer", "start", "ABC-1"])?.arguments == ["start", "ABC-1"])
    }

    @Test func invalidCommandsExitWithOne() {
        let unknown = HelperCLI.run(arguments: ["wat"], socketPath: missing)
        #expect(unknown.exitCode == 1)
        #expect(unknown.standardError.first?.contains("Unknown command") == true)
        #expect(HelperCLI.run(arguments: ["start"], socketPath: missing).exitCode == 1)
    }

    @Test func missingSocketExitsWithTwo() {
        let result = HelperCLI.run(arguments: ["agents"], socketPath: missing)
        #expect(result.exitCode == 2)
        #expect(result.standardError == ["Beth is not running. Open Beth first."])
    }

    @Test func answersMapToExitCodesAndLines() async throws {
        let directory = "/tmp/bt-\(UUID().uuidString.prefix(8))"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let socketPath = directory + "/beth.sock"
        let server = HelperSocketServer(socketPath: socketPath) { request in
            let command = (try? HelperCodec.decodeRequest(request).command) ?? ""
            return HelperCodec.encode(command == "agents" ? .success(["one", "two"]) : .failure("boom"))
        }
        try server.start()
        defer { server.stop() }
        let good = await Task.detached { HelperCLI.run(arguments: ["agents"], socketPath: socketPath) }.value
        #expect(good == HelperCLIResult(standardOutput: ["one", "two"], standardError: [], exitCode: 0))
        let bad = await Task.detached { HelperCLI.run(arguments: ["tasks"], socketPath: socketPath) }.value
        #expect(bad == HelperCLIResult(standardOutput: [], standardError: ["boom"], exitCode: 1))
    }
}
