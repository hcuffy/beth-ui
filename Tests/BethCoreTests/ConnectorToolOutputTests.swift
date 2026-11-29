import Foundation
import Testing

@testable import BethCore

struct ConnectorToolOutputTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot(status: AgentStatus, live: Bool = true, title: String = "Fix the build") -> SessionSnapshot {
        var summary = TranscriptSummary()
        summary.cwd = "/work/alpha"
        summary.branch = "feature/x"
        summary.customTitle = title
        summary.lastAssistantText = "SECRET TRANSCRIPT TEXT"
        let config = ConfigDirectory(path: "/home/user/.claude", label: "default", isDefault: true)
        let session = IndexedSession(id: SessionFixtures.firstId, config: config, path: "/home/user/.claude/x.jsonl", modified: now, summary: summary)
        return SessionSnapshot(session: session, status: status, isLive: live, paneId: "pane-1")
    }

    @Test func agentStatusHasOnlyTheAllowedFields() throws {
        let value = ConnectorAgentStatus.value(from: [snapshot(status: .needsPermission), snapshot(status: .idle, live: false)], detail: .withTitles)
        let agents = try #require(value["agents"]?.arrayValue)
        #expect(agents.count == 1)
        #expect(Set(try #require(agents[0].objectValue).keys) == ["title", "project", "branch", "status"])
        #expect(agents[0]["project"]?.stringValue == "alpha")
        #expect(agents[0]["status"]?.stringValue == "needs_permission")
        let rendered = value.renderedText
        #expect(!rendered.contains("SECRET"))
        #expect(!rendered.contains("/work"))
        #expect(!rendered.contains(SessionFixtures.firstId))
        #expect(!rendered.contains("pane-1"))
    }

    @Test func countsOnlyAgentStatusHasNoTitlesFoldersOrBranches() throws {
        let value = ConnectorAgentStatus.value(
            from: [snapshot(status: .needsPermission), snapshot(status: .needsPermission), snapshot(status: .idle, live: false)], detail: .countsOnly)
        #expect(value["count"] == .number(2))
        let statuses = try #require(value["statuses"]?.objectValue)
        #expect(Set(statuses.keys) == ["working", "waiting_for_reply", "needs_permission", "done_unseen", "idle"])
        #expect(statuses["needs_permission"] == .number(2))
        #expect(statuses["idle"] == .number(0))
        #expect(value["agents"] == nil)
        let rendered = value.renderedText
        for leaked in ["Fix the build", "alpha", "feature/x", "/work"] { #expect(!rendered.contains(leaked)) }
    }

    @Test func everyStatusHasAStableName() {
        let names = AgentStatus.allCases.map(ConnectorAgentStatus.statusName)
        #expect(names == ["working", "waiting_for_reply", "needs_permission", "done_unseen", "idle"])
    }

    @Test func agentTitlesAreSingleLineAndShort() throws {
        let value = ConnectorAgentStatus.value(
            from: [snapshot(status: .working, title: "line one\nline two" + String(repeating: "x", count: 300))], detail: .withTitles)
        let title = try #require(value["agents"]?.arrayValue?.first?["title"]?.stringValue)
        #expect(!title.contains("\n"))
        #expect(title.count <= 100)
    }

    private func input(withTimer timer: ConnectorTimerInfo? = ConnectorTimerInfo(isRunning: true, elapsed: "1:05", note: "Write tests"))
        -> ConnectorTodayInput
    {
        ConnectorTodayInput(
            now: now,
            meetings: [
                ConnectorMeeting(title: "Past", start: now.addingTimeInterval(-7200), end: now.addingTimeInterval(-3600)),
                ConnectorMeeting(title: "Standup", start: now.addingTimeInterval(1800), end: now.addingTimeInterval(3600)),
                ConnectorMeeting(title: "Review", start: now.addingTimeInterval(7200), end: now.addingTimeInterval(9000)),
            ],
            inboxItems: [
                ConnectorInboxItem(group: .reviews, title: "!12 Add feature"),
                ConnectorInboxItem(group: .slack, title: nil),
                ConnectorInboxItem(group: .agents, title: "Fix the build"),
            ],
            timer: timer)
    }

    @Test func countsOnlyHidesAllTitles() throws {
        let value = ConnectorTodayBuilder.value(from: input(), detail: .countsOnly)
        #expect(value["meetings"]?["count"] == .number(3))
        #expect(value["meetings"]?["nextStart"]?.stringValue == ConnectorTodayBuilder.timeText(now.addingTimeInterval(1800)))
        #expect(value["meetings"]?["items"] == nil)
        #expect(value["inbox"]?["total"] == .number(3))
        #expect(value["inbox"]?["groups"]?["reviews"] == .number(1))
        #expect(value["inbox"]?["groups"]?["pipelines"] == .number(0))
        #expect(value["inbox"]?["items"] == nil)
        #expect(value["timer"]?["running"]?.boolValue == true)
        #expect(value["timer"]?["elapsed"]?.stringValue == "1:05")
        #expect(value["timer"]?["note"] == nil)
        let rendered = value.renderedText
        for hidden in ["Standup", "Review", "Add feature", "Fix the build", "Write tests"] { #expect(!rendered.contains(hidden)) }
    }

    @Test func withTitlesAddsTitlesButNothingElse() throws {
        let value = ConnectorTodayBuilder.value(from: input(), detail: .withTitles)
        let items = try #require(value["meetings"]?["items"]?.arrayValue)
        #expect(items.map { $0["title"]?.stringValue } == ["Past", "Standup", "Review"])
        #expect(Set(try #require(items[0].objectValue).keys) == ["title", "start", "end"])
        let inbox = try #require(value["inbox"]?["items"]?.arrayValue)
        #expect(inbox.count == 2)
        #expect(Set(try #require(inbox[0].objectValue).keys) == ["group", "title"])
        #expect(value["timer"]?["note"]?.stringValue == "Write tests")
        #expect(Set(try #require(value.objectValue).keys) == ["generatedAt", "meetings", "inbox", "timer"])
    }

    @Test func disconnectedSourcesAreReportedAsSuch() {
        let value = ConnectorTodayBuilder.value(
            from: ConnectorTodayInput(now: now, meetings: nil, inboxItems: [], timer: nil), detail: .withTitles)
        #expect(value["meetings"] == .object(["connected": .bool(false)]))
        #expect(value["timer"] == .object(["connected": .bool(false)]))
        let stopped = ConnectorTodayBuilder.value(from: input(withTimer: ConnectorTimerInfo(isRunning: false)), detail: .withTitles)
        #expect(stopped["timer"] == .object(["connected": .bool(true), "running": .bool(false)]))
    }

    @Test func calendarEventsLeakNoLocationNotesOrLinks() throws {
        let base = CalendarFixtures.event("a", startingIn: 600, from: now)
        let rich = CalendarEvent(
            eventIdentifier: base.eventIdentifier, title: base.title, startDate: base.startDate, endDate: base.endDate, isAllDay: false,
            isCancelled: false, isDeclined: false, calendar: base.calendar, location: "Secret Room 7",
            notes: "agenda: https://meet.example.com/abc", url: URL(string: "https://meet.example.com/abc"), attendeeCount: 5)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let agenda = CalendarAgenda(events: [rich], now: now, calendar: calendar)
        let today = ConnectorTodayInput(now: now, agenda: agenda, entries: [InboxFixtures.entry()], timer: nil)
        let rendered = ConnectorTodayBuilder.value(from: today, detail: .withTitles).renderedText
        #expect(rendered.contains("Meeting a"))
        for hidden in ["Secret Room", "meet.example.com", "agenda", "attendee"] { #expect(!rendered.contains(hidden)) }
    }

    @Test func runnerDispatchesToTheDataSource() async throws {
        let writes = ConnectorWriteActions(approve: { _ in .rejected }, addTask: { _ throws(LocalTaskError) in throw .storage })
        let data = ConnectorDataSource(liveSessions: { [snapshot(status: .working)] }, today: { input() }, writes: writes)
        let runner = ConnectorToolRunner(data: data)
        let agents = try await runner.run(ConnectorToolCall(name: "get_agent_status", detail: .countsOnly))
        #expect(agents["count"] == .number(1))
        let today = try await runner.run(ConnectorToolCall(name: "list_today", detail: .withTitles))
        #expect(today["meetings"]?["items"] != nil)
        await #expect(throws: ConnectorToolError.failed) { try await runner.run(ConnectorToolCall(name: "nope", detail: .countsOnly)) }
    }
}
