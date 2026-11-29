import Foundation
import Testing

@testable import BethCore

@MainActor
struct HelperDispatcherTests {
    private func send(_ request: HelperRequest, to responder: FakeHelperResponder) async throws -> HelperResponse {
        let data = try HelperCodec.encode(request)
        let reply = await HelperDispatcher.handle(data, responder: responder)
        return try #require(HelperCodec.decodeResponse(reply))
    }

    @Test func routesEachCommandToTheResponder() async throws {
        let responder = FakeHelperResponder()
        let requests: [(HelperRequest, HelperCommand)] = [
            (HelperRequest(command: "agents"), .agents),
            (HelperRequest(command: "tasks"), .tasks),
            (HelperRequest(command: "start", arguments: ["ABC-1"]), .start(identifier: "ABC-1")),
            (HelperRequest(command: "jump", arguments: ["alpha"]), .jump(name: "alpha")),
            (HelperRequest(command: "timer", arguments: ["start", "ABC-1"]), .timer(.start(identifier: "ABC-1"))),
            (HelperRequest(command: "timer", arguments: ["stop"]), .timer(.stop)),
            (HelperRequest(command: "timer"), .timer(.status)),
            (HelperRequest(command: "slack"), .slack),
            (HelperRequest(command: "open", arguments: ["beth"]), .open(project: "beth")),
        ]
        for (request, _) in requests {
            #expect(try await send(request, to: responder) == .success(["ok"]))
        }
        #expect(responder.received == requests.map(\.1))
    }

    @Test func invalidRequestsNeverReachTheResponder() async throws {
        let responder = FakeHelperResponder()
        let unknown = try await send(HelperRequest(command: "format-disk"), to: responder)
        #expect(unknown.ok == false)
        #expect(unknown.error?.contains("Unknown command") == true)
        let wrong = try await send(HelperRequest(command: "start"), to: responder)
        #expect(wrong.error?.contains("Usage: beth start <ID>") == true)
        let garbage = HelperCodec.decodeResponse(await HelperDispatcher.handle(Data("zzz\n".utf8), responder: responder))
        #expect(garbage?.ok == false)
        #expect(responder.received.isEmpty)
    }

    @Test func responderFailuresPassThrough() async throws {
        let responder = FakeHelperResponder()
        responder.response = .failure("No task found for XYZ-9.")
        let reply = try await send(HelperRequest(command: "start", arguments: ["XYZ-9"]), to: responder)
        #expect(reply == .failure("No task found for XYZ-9."))
    }

    @Test func replyLinesAreSanitizedToSingleLines() async throws {
        let responder = FakeHelperResponder()
        responder.response = .success(["a\nb\u{1B}[31m", "tab\there"])
        let reply = try await send(HelperRequest(command: "agents"), to: responder)
        #expect(reply.lines == ["a b[31m", "tab here"])
    }
}
