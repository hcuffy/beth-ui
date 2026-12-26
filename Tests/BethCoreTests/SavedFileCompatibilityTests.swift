import Foundation
import Testing

@testable import BethCore

struct SavedFileCompatibilityTests {
    private func paths(writing text: String, to name: String) throws -> BethSupportPaths {
        let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try text.write(toFile: directory + "/" + name, atomically: true, encoding: .utf8)
        return BethSupportPaths(directory: directory)
    }

    @Test func widgetsSavedWithoutApprovalsLoadAsUnapproved() throws {
        let json = """
            {"version": 1, "widgets": [{"id": "11111111-1111-1111-1111-111111111111",
            "serverId": "22222222-2222-2222-2222-222222222222", "toolName": "echo", "arguments": {}, "title": "Echo",
            "refreshMinutes": 5, "notifiesOnChange": false, "placements": ["menuBar"]}]}
            """
        let widgets = try McpWidgetsStorage(paths: try paths(writing: json, to: "mcp-widgets.json")).load()
        #expect(widgets.count == 1)
        #expect(widgets.first?.scheduledRunApproval == nil)
        #expect(widgets.first?.isScheduledRunApproved == false)
    }

    @Test func focusStateSavedWithoutHandledChatsLoads() throws {
        let json = """
            {"version": 1, "focusStartedAt": "2027-01-15T08:00:00Z", "teamId": "T000", "entries": []}
            """
        let state = try FocusPendingStorage(paths: try paths(writing: json, to: "focus-pending.json")).load()
        #expect(state.teamId == "T000")
        #expect(state.focusStartedAt != nil)
        #expect(state.handledChannelIds.isEmpty)
    }

    @Test func unencodableArgumentsNeverCountAsApproved() {
        var widget = McpWidget(serverId: UUID(), toolName: "echo", arguments: ["limit": .number(.nan)], title: "x")
        widget.scheduledRunApproval = McpScheduledRunApproval(serverId: widget.serverId, toolName: "echo", arguments: [:])
        #expect(widget.currentRunApproval == nil)
        #expect(!widget.isScheduledRunApproved)
    }

    @Test func spokenWidgetRefreshAsksForConfirmation() {
        #expect(PaletteVoicePolicy.risk(forItemId: "mcp-widget:\(UUID().uuidString)") == .confirm)
    }
}
