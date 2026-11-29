import Foundation
import Testing

@testable import BethCore

@MainActor
struct McpPaletteEntriesTests {
    private let fixture = McpWidgetsFixture()

    @Test func connectedServerListsToolsAndDisconnectedOneListsConnect() async throws {
        let connected = try fixture.addHttp(name: "Alpha")
        let other = try fixture.addHttp(name: "Beta")
        await fixture.servers.connect(id: connected)
        let entries = McpPaletteEntries.entries(servers: fixture.servers, widgets: fixture.widgets)
        let titles = entries.map(\.item.title)
        #expect(titles.contains("Alpha: echo"))
        #expect(titles.contains("Connect Beta"))
        #expect(!titles.contains("Connect Alpha"))
        #expect(!titles.contains("Beta: echo"))
        #expect(entries.first { $0.item.title == "Connect Beta" }?.action == .connect(serverId: other))
        #expect(entries.first { $0.item.title == "Alpha: echo" }?.action == .runTool(serverId: connected, toolName: "echo"))
    }

    @Test func eachWidgetGetsARefreshAction() async throws {
        let id = try fixture.addHttp(name: "Alpha")
        await fixture.servers.connect(id: id)
        let widget = McpWidget(serverId: id, toolName: "echo", arguments: [:], title: "Pinned echo")
        try fixture.widgets.pin(widget, tool: McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true)))
        let entries = McpPaletteEntries.entries(servers: fixture.servers, widgets: fixture.widgets)
        #expect(entries.contains { $0.item.title == "Refresh Pinned echo" && $0.action == .refreshWidget(id: widget.id) })
    }
}
