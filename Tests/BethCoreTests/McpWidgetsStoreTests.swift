import Foundation
import Testing

@testable import BethCore

@MainActor
struct McpWidgetsStoreTests {
    private let fixture = McpWidgetsFixture()

    private func callCount() -> Int { fixture.client.calls.count }

    @Test func pinRefusesWriteToolsSecretArgumentsAndEmptyPlacements() throws {
        let id = try fixture.addHttp()
        let write = McpWidget(serverId: id, toolName: "create_issue", arguments: [:], title: "x")
        #expect(throws: McpWidgetError.notReadOnly) { try fixture.widgets.pin(write, tool: McpToolDescriptor(name: "create_issue")) }
        let readOnly = McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true))
        let secret = McpWidget(serverId: id, toolName: "echo", arguments: ["api_key": .string("x")], title: "x")
        #expect(throws: McpWidgetError.secretLike("api_key")) { try fixture.widgets.pin(secret, tool: readOnly) }
        let none = McpWidget(serverId: id, toolName: "echo", arguments: [:], title: "x", settings: McpWidgetSettings(placements: []))
        #expect(throws: McpWidgetError.noPlacement) { try fixture.widgets.pin(none, tool: readOnly) }
        #expect(fixture.widgets.widgets.isEmpty)
    }

    @Test func pinnedWidgetsSurviveARestart() throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        let reloaded = McpWidgetsStore(
            servers: fixture.servers,
            dependencies: McpWidgetsDependencies(storage: McpWidgetsStorage(paths: BethSupportPaths(directory: fixture.directory)))
        ).loaded()
        #expect(reloaded.widgets == [widget])
        try fixture.widgets.unpin(id: widget.id)
        #expect(fixture.widgets.widgets.isEmpty)
    }

    @Test func newerVersionFileDisablesPinningAndStaysUntouched() throws {
        try FileManager.default.createDirectory(atPath: fixture.directory, withIntermediateDirectories: true)
        let path = fixture.directory + "/mcp-widgets.json"
        try "{\"version\": 9, \"widgets\": []}".write(toFile: path, atomically: true, encoding: .utf8)
        let store = McpWidgetsStore(
            servers: fixture.servers,
            dependencies: McpWidgetsDependencies(storage: McpWidgetsStorage(paths: BethSupportPaths(directory: fixture.directory)))
        ).loaded()
        #expect(store.isPinningDisabled)
        let widget = McpWidget(serverId: UUID(), toolName: "echo", arguments: [:], title: "x")
        #expect(throws: McpWidgetError.self) {
            try store.pin(widget, tool: McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true)))
        }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "{\"version\": 9, \"widgets\": []}")
    }

    @Test func intervalRefreshRunsOnlyWhileVisible() async throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 0)
        fixture.widgets.viewerAppeared(.inbox)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 1)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 1)
        fixture.advance(minutes: 5)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 2)
        fixture.widgets.viewerDisappeared(.inbox)
        fixture.advance(minutes: 5)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 2)
        guard case .loaded(let text, _) = fixture.widgets.state(for: widget.id) else {
            Issue.record("expected loaded")
            return
        }
        #expect(text == "ok")
    }

    @Test func menuBarOnlyWidgetIgnoresInboxVisibility() async throws {
        let id = try fixture.addHttp()
        try fixture.pin(serverId: id, placements: [.menuBar])
        fixture.widgets.viewerAppeared(.inbox)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 0)
    }

    @Test func notifyWidgetsRefreshInTheBackgroundAndFirstLoadNeverNotifies() async throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        await fixture.widgets.refreshDueWidgets()
        #expect(callCount() == 1)
        #expect(fixture.notifiedIds.isEmpty)
        fixture.advance(minutes: 5)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.notifiedIds.isEmpty)
        fixture.client.setResult("changed")
        fixture.advance(minutes: 5)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.notifiedIds == [widget.id])
        fixture.advance(minutes: 5)
        await fixture.widgets.refreshDueWidgets()
        #expect(fixture.notifiedIds == [widget.id])
    }

    @Test func refreshFailsWithoutCallingWhenTheToolIsNoLongerReadOnly() async throws {
        let changedFixture = McpWidgetsFixture(tools: [McpToolDescriptor(name: "echo")])
        let id = try changedFixture.addHttp()
        let widget = try changedFixture.pin(serverId: id, notifies: true)
        await changedFixture.widgets.refresh(id: widget.id)
        #expect(changedFixture.widgets.state(for: widget.id) == .failed(message: "The tool is no longer read-only."))
        #expect(changedFixture.client.calls.isEmpty)
        #expect(changedFixture.notifiedIds.isEmpty)
        #expect(changedFixture.widgets.fullText(for: widget.id) == nil)
    }

    @Test func resultOfAWidgetUnpinnedDuringTheCallIsDropped() async throws {
        let slow = McpWidgetsFixture(callDelay: .milliseconds(300))
        let id = try slow.addHttp()
        let widget = try slow.pin(serverId: id)
        let task = Task { await slow.widgets.refresh(id: widget.id) }
        #expect(await waitUntil { slow.client.calls.count == 1 })
        try slow.widgets.unpin(id: widget.id)
        await task.value
        #expect(slow.widgets.fullText(for: widget.id) == nil)
        #expect(slow.widgets.state(for: widget.id) == .idle)
        #expect(slow.notifiedIds.isEmpty)
    }

    @Test func resultOfAWidgetEditedDuringTheCallIsDropped() async throws {
        let slow = McpWidgetsFixture(callDelay: .milliseconds(300))
        let id = try slow.addHttp()
        var widget = try slow.pin(serverId: id)
        let task = Task { await slow.widgets.refresh(id: widget.id) }
        #expect(await waitUntil { slow.client.calls.count == 1 })
        widget.arguments = ["query": .string("new")]
        try slow.widgets.update(widget)
        await task.value
        #expect(slow.widgets.fullText(for: widget.id) == nil)
        if case .loaded = slow.widgets.state(for: widget.id) { Issue.record("the old result must not land on the edited widget") }
    }

    @Test func changeDetectionComparesTheFullTextNotThePreview() async throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id, notifies: true)
        let prefix = String(repeating: "a", count: 2_500)
        fixture.client.setResult(prefix + "1")
        await fixture.widgets.refresh(id: widget.id)
        fixture.client.setResult(prefix + "2")
        await fixture.widgets.refresh(id: widget.id)
        #expect(fixture.notifiedIds == [widget.id])
        guard case .loaded(let text, _) = fixture.widgets.state(for: widget.id) else {
            Issue.record("expected loaded")
            return
        }
        #expect(text.count == 2_000)
        #expect(fixture.widgets.fullText(for: widget.id)?.count == 2_501)
    }

    @Test func removedOrDisabledServerMeansServerMissing() async throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        await fixture.widgets.refresh(id: widget.id)
        try fixture.accounts.setEnabled(false, for: id)
        await fixture.servers.sync()
        await fixture.widgets.refresh(id: widget.id)
        #expect(fixture.widgets.state(for: widget.id) == .serverMissing)
    }

    @Test func unconfirmedStdioServerNeverStartsAClient() async throws {
        let id = try fixture.addStdio()
        let widget = try fixture.pin(serverId: id, notifies: true)
        await fixture.widgets.refreshDueWidgets()
        await fixture.widgets.refresh(id: widget.id)
        #expect(fixture.widgets.state(for: widget.id) == .needsConfirmation)
        #expect(fixture.clientCount == 0)
        #expect(callCount() == 0)
    }

    @Test func widgetRunsDoNotReplaceTheSectionResult() async throws {
        let id = try fixture.addHttp()
        let widget = try fixture.pin(serverId: id)
        await fixture.widgets.refresh(id: widget.id)
        #expect(fixture.servers.lastResults.isEmpty)
    }
}
