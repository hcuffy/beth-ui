import Foundation
import Testing

@testable import BethCore

struct HelperProtocolTests {
    private func parse(_ command: String, _ arguments: [String] = [], version: Int = 1) throws(HelperError) -> HelperCommand {
        try HelperCommand.parse(HelperRequest(command: command, arguments: arguments, version: version))
    }

    @Test func requestRoundTripsAsOneNewlineTerminatedLine() throws {
        let data = try HelperCodec.encode(HelperRequest(command: "jump", arguments: ["alpha"]))
        #expect(data.last == UInt8(ascii: "\n"))
        #expect(data.filter { $0 == UInt8(ascii: "\n") }.count == 1)
        #expect(try HelperCodec.decodeRequest(data) == HelperRequest(command: "jump", arguments: ["alpha"]))
    }

    @Test func requestJsonUsesTheDocumentedKeys() throws {
        let text = "{\"version\":1,\"command\":\"agents\",\"arguments\":[]}\n"
        #expect(try HelperCodec.decodeRequest(Data(text.utf8)) == HelperRequest(command: "agents"))
    }

    @Test func decodeRejectsMissingNewlineTrailingDataAndGarbage() {
        #expect(throws: HelperError.invalidRequest) { try HelperCodec.decodeRequest(Data("{\"version\":1}".utf8)) }
        #expect(throws: HelperError.invalidRequest) { try HelperCodec.decodeRequest(Data("{}\n{}\n".utf8)) }
        #expect(throws: HelperError.invalidRequest) { try HelperCodec.decodeRequest(Data("nope\n".utf8)) }
    }

    @Test func requestsOverSixteenKilobytesAreRejected() {
        let data = Data(repeating: UInt8(ascii: "a"), count: HelperLimits.maximumRequestBytes + 1)
        #expect(throws: HelperError.requestTooLarge) { try HelperCodec.decodeRequest(data) }
    }

    @Test func parsesEveryCommand() throws {
        #expect(try parse("agents") == .agents)
        #expect(try parse("tasks") == .tasks)
        #expect(try parse("slack") == .slack)
        #expect(try parse("start", ["ABC-1"]) == .start(identifier: "ABC-1"))
        #expect(try parse("jump", ["alpha"]) == .jump(name: "alpha"))
        #expect(try parse("open", ["beth"]) == .open(project: "beth"))
        #expect(try parse("timer") == .timer(.status))
        #expect(try parse("timer", ["stop"]) == .timer(.stop))
        #expect(try parse("timer", ["start", "ABC-1"]) == .timer(.start(identifier: "ABC-1")))
    }

    @Test func rejectsUnknownCommandsAndWrongCounts() {
        #expect(throws: HelperError.unknownCommand("rm")) { try parse("rm") }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth agents")) { try parse("agents", ["x"]) }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth start <ID>")) { try parse("start") }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth jump <name>")) { try parse("jump", ["a", "b"]) }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth timer [start <ID> | stop]")) { try parse("timer", ["start"]) }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth timer [start <ID> | stop]")) { try parse("timer", ["pause"]) }
        #expect(throws: HelperError.wrongArgumentCount(usage: "beth timer [start <ID> | stop]")) { try parse("timer", ["stop", "x"]) }
    }

    @Test func rejectsBadArguments() {
        #expect(throws: HelperError.argumentTooLong) { try parse("jump", [String(repeating: "a", count: 201)]) }
        #expect(throws: HelperError.controlCharacter) { try parse("jump", ["a\u{1B}[0m"]) }
        #expect(throws: HelperError.controlCharacter) { try parse("jump", ["a\nb"]) }
        #expect(throws: HelperError.emptyArgument) { try parse("jump", [""]) }
        #expect(throws: HelperError.unsupportedVersion(2)) { try parse("agents", version: 2) }
        #expect(throws: Never.self) { try parse("jump", [String(repeating: "a", count: 200)]) }
    }

    @Test func responseRoundTripsAndKeepsDocumentedShape() throws {
        let success = HelperCodec.encode(HelperResponse.success(["a", "b"]))
        #expect(String(decoding: success, as: UTF8.self).contains("\"ok\":true"))
        #expect(HelperCodec.decodeResponse(success) == .success(["a", "b"]))
        let failure = HelperCodec.encode(HelperResponse.failure("nope"))
        #expect(HelperCodec.decodeResponse(failure) == .failure("nope"))
    }

    @Test func largeResponsesAreTruncatedUnderTheLimit() {
        let lines = (0..<20_000).map { _ in String(repeating: "x", count: 100) }
        let data = HelperCodec.encode(.success(lines))
        #expect(data.count <= HelperLimits.maximumResponseBytes)
        let decoded = HelperCodec.decodeResponse(data)
        #expect(decoded?.ok == true)
        #expect(decoded?.lines?.last?.contains("more lines not shown") == true)
    }

    @Test func peerCheckAllowsOnlyOwnUser() {
        #expect(HelperPeer.isAllowed(peerUserId: 501, ownUserId: 501))
        #expect(!HelperPeer.isAllowed(peerUserId: 0, ownUserId: 501))
    }
}
