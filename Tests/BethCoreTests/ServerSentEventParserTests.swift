import Foundation
import Testing

@testable import BethCore

struct ServerSentEventParserTests {
    @Test func parsesEventWithNameAndMultilineData() {
        var parser = ServerSentEventParser()
        #expect(parser.feed(line: "event: message") == nil)
        #expect(parser.feed(line: "data: first") == nil)
        #expect(parser.feed(line: "data:second") == nil)
        let event = parser.feed(line: "")
        #expect(event == ServerSentEvent(name: "message", data: "first\nsecond"))
    }

    @Test func ignoresCommentsUnknownFieldsAndEmptyEvents() {
        var parser = ServerSentEventParser()
        #expect(parser.feed(line: ": keep-alive") == nil)
        #expect(parser.feed(line: "id: 5") == nil)
        #expect(parser.feed(line: "retry: 1000") == nil)
        #expect(parser.feed(line: "") == nil)
    }

    @Test func finishDispatchesAnUnterminatedEvent() {
        var parser = ServerSentEventParser()
        _ = parser.feed(line: "data: tail")
        #expect(parser.finish()?.data == "tail")
        #expect(parser.finish() == nil)
    }

    @Test func firstDataSkipsOtherIds() throws {
        let text = """
            event: message\r
            data: {"jsonrpc":"2.0","method":"notifications/progress","params":{}}\r
            \r
            data: {"jsonrpc":"2.0","id":9,"result":{}}\r
            \r
            data: {"jsonrpc":"2.0","id":2,"result":{"tools":[]}}\r
            \r

            """
        let data = try #require(ServerSentEventParser.firstData(matching: 2, in: text))
        #expect(JsonRpc.responseId(of: data) == 2)
        #expect(ServerSentEventParser.firstData(matching: 5, in: text) == nil)
    }
}

struct McpLineBufferTests {
    @Test func splitsLinesAcrossChunksAndStripsCarriageReturns() throws {
        var buffer = McpLineBuffer()
        #expect(try buffer.append(Data("abc".utf8)).isEmpty)
        let lines = try buffer.append(Data("def\r\nsecond\nrest".utf8))
        #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["abcdef", "second"])
        #expect(buffer.flush().map { String(decoding: $0, as: UTF8.self) } == "rest")
        #expect(buffer.flush() == nil)
    }

    @Test func joinsALongLineFedOneByteAtATime() throws {
        var buffer = McpLineBuffer()
        let byte = Data("x".utf8)
        var emitted = 0
        for _ in 0..<200_000 {
            emitted += try buffer.append(byte).count
        }
        #expect(emitted == 0)
        let lines = try buffer.append(Data("\nnext\n".utf8))
        #expect(lines.map(\.count) == [200_000, 4])
        #expect(buffer.flush() == nil)
    }

    @Test func rejectsMoreThanTheLimit() throws {
        var buffer = McpLineBuffer(limit: 10)
        _ = try buffer.append(Data("12345\n".utf8))
        #expect(throws: McpTestError.responseTooLarge) { try buffer.append(Data("12345678901".utf8)) }
    }
}
