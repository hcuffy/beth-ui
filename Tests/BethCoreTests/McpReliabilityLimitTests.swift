import Foundation
import Synchronization
import Testing

@testable import BethCore

struct McpStreamLimitTests {
    private func drain(_ collector: McpStreamCollector) async -> [Data] {
        collector.finishOutput()
        var received: [Data] = []
        while let line = await collector.nextLine() { received.append(line) }
        return received
    }

    @Test func anAnswerWithALoneSurrogateIsStillDelivered() async {
        let collector = McpStreamCollector()
        let answer = #"{"jsonrpc":"2.0","id":3,"result":{"_meta":{"x":"cut \ud83d"}}}"#
        collector.consumeOutput(Data((answer + "\n").utf8))
        let received = await drain(collector)
        #expect(received == [Data(answer.utf8)])
        #expect(received.first.flatMap(JsonRpc.responseId(of:)) == 3)
    }

    @Test func unreadNotificationsStopAtOneMebibyte() async {
        let collector = McpStreamCollector()
        let notification = #"{"jsonrpc":"2.0","method":"note","params":""# + String(repeating: "a", count: 400_000) + "\"}\n"
        for _ in 0..<3 { collector.consumeOutput(Data(notification.utf8)) }
        #expect(await drain(collector).count == 2)
        #expect(collector.failure == nil)
    }

    @Test func unreadAnswersStopAtFourMebibytes() async {
        let collector = McpStreamCollector()
        let answer = #"{"jsonrpc":"2.0","id":1,"result":""# + String(repeating: "a", count: 900_000) + "\"}\n"
        for _ in 0..<4 { collector.consumeOutput(Data(answer.utf8)) }
        #expect(collector.failure == nil)
        collector.consumeOutput(Data(answer.utf8))
        #expect(collector.failure == .responseTooLarge)
        #expect(await drain(collector).count == 4)
    }
}

@Suite(.usesPipes, .serialized)
struct McpPingLimitTests {
    @Test func stdioKeepsAtMostEightPingRepliesWaiting() async throws {
        let pipe = Pipe()
        let writer = McpStdinWriter(handle: pipe.fileHandleForWriting)
        let blocking = Task { await writer.write(Data(repeating: 0x61, count: 1_048_576)) }
        let reading = pipe.fileHandleForReading
        _ = await BlockingWork.run { reading.readData(ofLength: 1) }
        for _ in 0..<20 { writer.sendPingReply(Data("pong".utf8)) }
        writer.close()
        let rest = await BlockingWork.run { reading.readDataToEndOfFile() }
        #expect(await blocking.value)
        #expect(String(decoding: rest, as: UTF8.self).components(separatedBy: "pong").count - 1 == 8)
    }

    @Test func httpKeepsAtMostEightPingRepliesWaiting() async throws {
        let host = "flood.example.com"
        let replies = Mutex(0)
        StubProtocol.register(host: host) { recorded in
            if recorded.body.contains("\"result\":{}") {
                replies.withLock { $0 += 1 }
                return StubExchange(status: 202, headers: [:], body: "", delay: 1)
            }
            let ping = "data: {\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"ping\"}\n\n"
            let body = String(repeating: ping, count: 20) + "data: {\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{}}\n\n"
            return StubExchange(status: 200, headers: ["Content-Type": "text/event-stream"], body: body)
        }
        let configuration = HardenedSession.configuration()
        configuration.protocolClasses = [StubProtocol.self]
        let spec = McpHttpSpec(url: try #require(URL(string: "https://\(host)/mcp")), headers: [:])
        let transport = McpHttpTransport(spec: spec, configuration: configuration)
        let request = try JsonRpc.request(id: 5, method: "tools/call", params: McpEmptyObject())
        _ = try await transport.send(request, expectingResponseTo: 5)
        #expect(await waitUntil(timeout: .seconds(30)) { replies.withLock { $0 } >= 8 })
        try await Task.sleep(for: .milliseconds(500))
        #expect(replies.withLock { $0 } == 8)
        await transport.close()
    }
}
