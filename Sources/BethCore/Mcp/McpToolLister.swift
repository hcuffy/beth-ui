import Foundation

struct McpToolListing: Sendable {
    var tools: [McpToolDescriptor]
    var nextId: Int
}

enum McpToolLister {
    static let maxPages = 10
    static let maxTools = 500

    static func list(over transport: any McpTransport, firstId: Int) async throws -> McpToolListing {
        var tools: [McpToolDescriptor] = []
        var cursor: String?
        var id = firstId
        for _ in 0..<maxPages {
            let request = try JsonRpc.request(id: id, method: "tools/list", params: McpListParams(cursor: cursor))
            guard let response = try await transport.send(request, expectingResponseTo: id) else {
                throw McpTestError.invalidResponse("no answer to tools/list")
            }
            id += 1
            let page = try JsonRpc.decodeResult(McpToolsListResult.self, from: response)
            tools.append(contentsOf: page.tools)
            guard let next = page.nextCursor, !next.isEmpty, tools.count < maxTools else { break }
            cursor = next
        }
        return McpToolListing(tools: Array(tools.prefix(maxTools)), nextId: id)
    }
}
