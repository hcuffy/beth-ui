import Foundation
import Testing

@testable import BethCore

struct ConnectorHttpParserTests {
    private func raw(_ text: String) -> Data { Data(text.utf8) }

    private func post(_ body: String, extra: String = "") -> Data {
        raw("POST /mcp HTTP/1.1\r\nHost: a\r\nContent-Length: \(body.utf8.count)\r\n\(extra)\r\n" + body)
    }

    @Test func parsesAPostWithBodyAndLowercasesHeaderNames() {
        let result = ConnectorHttpParser.parse(post("{}", extra: "Authorization: Bearer abc\r\n"))
        guard case .complete(let request) = result else { Issue.record("not complete"); return }
        #expect(request.method == "POST")
        #expect(request.path == "/mcp")
        #expect(request.body == Data("{}".utf8))
        #expect(request.header("AUTHORIZATION") == "Bearer abc")
    }

    @Test func waitsForHeadersAndBody() {
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nHost")) == .incomplete)
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: 5\r\n\r\nab")) == .incomplete)
    }

    @Test func dropsTheQueryAndIgnoresBytesAfterTheBody() {
        let data = raw("POST /mcp?x=1 HTTP/1.1\r\nContent-Length: 2\r\n\r\n{}EXTRA")
        guard case .complete(let request) = ConnectorHttpParser.parse(data) else { Issue.record("not complete"); return }
        #expect(request.path == "/mcp")
        #expect(request.body == Data("{}".utf8))
    }

    @Test func getWithoutLengthIsComplete() {
        guard case .complete(let request) = ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\n\r\n")) else { Issue.record("not complete"); return }
        #expect(request.method == "GET")
        #expect(request.body.isEmpty)
    }

    @Test func rejectsChunkedAndMissingLengthOnPost() {
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n")) == .rejected(status: 411))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nHost: a\r\n\r\n")) == .rejected(status: 411))
    }

    @Test func rejectsBadLengths() {
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: abc\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: -1\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: 65537\r\n\r\n")) == .rejected(status: 413))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: 65536\r\n\r\n")) == .incomplete)
    }

    @Test func rejectsMalformedRequestLines() {
        #expect(ConnectorHttpParser.parse(raw("POST /mcp\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("post /mcp HTTP/1.1\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("POST mcp HTTP/1.1\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp HTTP/2.0\r\n\r\n")) == .rejected(status: 505))
        #expect(ConnectorHttpParser.parse(raw("POST /mcp FTP/1.1\r\n\r\n")) == .rejected(status: 400))
    }

    @Test func rejectsMalformedHeaders() {
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\nNoColon\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\nBad Name: x\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\nX: a\r\nx: b\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\nX: a\u{0}b\r\n\r\n")) == .rejected(status: 400))
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\n folded: x\r\n\r\n")) == .rejected(status: 400))
    }

    @Test func limitsHeaderCountAndSize() {
        let many = (0..<33).map { "X-\($0): v\r\n" }.joined()
        #expect(ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\n" + many + "\r\n")) == .rejected(status: 431))
        let allowed = (0..<32).map { "X-\($0): v\r\n" }.joined()
        guard case .complete = ConnectorHttpParser.parse(raw("GET /mcp HTTP/1.1\r\n" + allowed + "\r\n")) else {
            Issue.record("32 headers must pass"); return
        }
        let huge = "GET /mcp HTTP/1.1\r\nX: " + String(repeating: "a", count: 17000)
        #expect(ConnectorHttpParser.parse(raw(huge + "\r\n\r\n")) == .rejected(status: 431))
        #expect(ConnectorHttpParser.parse(raw(huge)) == .rejected(status: 431))
    }

    @Test func responsesCarryLengthAndCloseAndSortedHeaders() {
        let text = String(decoding: ConnectorHttpResponse.json(body: Data("{}".utf8)).serialized(), as: UTF8.self)
        #expect(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(text.contains("Connection: close\r\n"))
        #expect(text.contains("Content-Length: 2\r\n"))
        #expect(text.contains("Content-Type: application/json\r\n"))
        #expect(text.hasSuffix("\r\n\r\n{}"))
    }
}
