import Foundation
import Testing

@testable import BethCore

struct McpToolListingTests {
    private static let initialize = #"{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"demo","version":"2.0"}}}"#

    @Test func descriptorDecodesAllFieldsAndToleratesBadHints() throws {
        let text = """
            {"name":"create_item","title":"Create","description":"Makes one","inputSchema":{"type":"object","properties":{"a":{"type":"string"}}},
             "annotations":{"title":"T","readOnlyHint":false,"destructiveHint":"yes","idempotentHint":true,"openWorldHint":true}}
            """
        let tool = try JSONDecoder().decode(McpToolDescriptor.self, from: Data(text.utf8))
        #expect(tool.name == "create_item")
        #expect(tool.title == "Create")
        #expect(tool.description == "Makes one")
        #expect(tool.inputSchema["properties"]?["a"]?["type"] == .string("string"))
        #expect(tool.annotations?.readOnlyHint == false)
        #expect(tool.annotations?.destructiveHint == nil)
        #expect(tool.annotations?.idempotentHint == true)
        #expect(tool.annotations?.openWorldHint == true)
        let bare = try JSONDecoder().decode(McpToolDescriptor.self, from: Data(#"{"name":"x"}"#.utf8))
        #expect(bare.inputSchema == .object([:]))
        #expect(bare.annotations == nil)
    }

    @Test func listingFollowsCursorsAcrossPages() async throws {
        let transport = ScriptedTransport(responses: [
            1: Self.initialize,
            2: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"a"},{"name":"b"}],"nextCursor":"p2"}}"#,
            3: #"{"jsonrpc":"2.0","id":3,"result":{"tools":[{"name":"c"}]}}"#,
        ])
        let result = try await McpHandshake(clientVersion: "1.0").connect(over: transport)
        #expect(result.tools.map(\.name) == ["a", "b", "c"])
        #expect(result.summary.toolCount == 3)
        #expect(result.nextId == 4)
        let sent = await transport.sent.map { String(decoding: $0, as: UTF8.self) }
        #expect(sent.count == 4)
        #expect(!sent[2].contains("cursor"))
        #expect(sent[3].contains(#""cursor":"p2""#))
    }

    @Test func listingStopsAfterTenPages() async throws {
        var responses: [Int: String] = [1: Self.initialize]
        for id in 2...20 {
            responses[id] = #"{"jsonrpc":"2.0","id":\#(id),"result":{"tools":[{"name":"t\#(id)"}],"nextCursor":"more"}}"#
        }
        let transport = ScriptedTransport(responses: responses)
        let listing = try await McpToolLister.list(over: transport, firstId: 2)
        #expect(listing.tools.count == 10)
        #expect(listing.nextId == 12)
    }

    @Test func listingStopsAtFiveHundredTools() async throws {
        let names = (0..<300).map { #"{"name":"t\#($0)"}"# }.joined(separator: ",")
        let transport = ScriptedTransport(responses: [
            2: #"{"jsonrpc":"2.0","id":2,"result":{"tools":[\#(names)],"nextCursor":"n"}}"#,
            3: #"{"jsonrpc":"2.0","id":3,"result":{"tools":[\#(names)],"nextCursor":"n"}}"#,
            4: #"{"jsonrpc":"2.0","id":4,"result":{"tools":[{"name":"never"}]}}"#,
        ])
        let listing = try await McpToolLister.list(over: transport, firstId: 2)
        #expect(listing.tools.count == 500)
        #expect(listing.nextId == 4)
    }

    @Test func resultContentIsMappedToText() throws {
        let text = """
            {"content":[{"type":"text","text":"hello"},{"type":"image","data":"x"},{"type":"audio","data":"y"},
            {"type":"resource","resource":{"uri":"u","text":"inside"}},{"type":"resource","resource":{"uri":"u","blob":"b"}},
            {"type":"video"}],"structuredContent":{"n":1},"isError":true}
            """
        let decoded = try JSONDecoder().decode(McpToolCallResult.self, from: Data(text.utf8))
        let result = McpToolResult(decoded: decoded)
        #expect(result.text == "hello\n[image omitted]\n[audio omitted]\ninside\n[resource omitted]\n[video omitted]")
        #expect(result.structured == .object(["n": .integer(1)]))
        #expect(result.isError)
    }

    @Test func emptyResultIsEmptyText() throws {
        let result = McpToolResult(decoded: try JSONDecoder().decode(McpToolCallResult.self, from: Data("{}".utf8)))
        #expect(result == McpToolResult(text: ""))
    }

    @Test func unauthorizedAndTimeoutMessages() {
        #expect(McpTestError.needsLogin(McpAuthChallenge()).message == "This server needs a login.")
        #expect(McpTestError.http(status: 403).message == "The server answered with HTTP 403 Forbidden.")
        #expect(McpTestError.timedOut(seconds: 60).message == "The server did not answer within 60 seconds.")
    }
}
