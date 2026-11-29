import Foundation

public enum ConnectorTodayBuilder {
    public static func timeText(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    public static func value(from input: ConnectorTodayInput, detail: ConnectorDetail) -> JsonValue {
        .object([
            "generatedAt": .string(timeText(input.now)),
            "meetings": meetings(input, detail: detail),
            "inbox": inbox(input.inboxItems, detail: detail),
            "timer": timer(input.timer, detail: detail),
        ])
    }

    private static func meetings(_ input: ConnectorTodayInput, detail: ConnectorDetail) -> JsonValue {
        guard let meetings = input.meetings else { return .object(["connected": .bool(false)]) }
        var result: [String: JsonValue] = ["connected": .bool(true), "count": .number(Double(meetings.count))]
        if let next = meetings.filter({ $0.start > input.now }).min(by: { $0.start < $1.start }) {
            result["nextStart"] = .string(timeText(next.start))
        }
        if detail == .withTitles {
            result["items"] = .array(
                meetings.sorted { $0.start < $1.start }.map { meeting in
                    .object([
                        "title": .string(ConnectorText.clean(meeting.title)), "start": .string(timeText(meeting.start)),
                        "end": .string(timeText(meeting.end)),
                    ])
                })
        }
        return .object(result)
    }

    private static func inbox(_ items: [ConnectorInboxItem], detail: ConnectorDetail) -> JsonValue {
        var groups: [String: JsonValue] = [:]
        for group in InboxGroup.allCases {
            groups[group.rawValue] = .number(Double(items.filter { $0.group == group }.count))
        }
        var result: [String: JsonValue] = ["total": .number(Double(items.count)), "groups": .object(groups)]
        if detail == .withTitles {
            result["items"] = .array(
                items.compactMap { item in
                    guard let title = item.title else { return nil }
                    return .object(["group": .string(item.group.rawValue), "title": .string(ConnectorText.clean(title))])
                })
        }
        return .object(result)
    }

    private static func timer(_ timer: ConnectorTimerInfo?, detail: ConnectorDetail) -> JsonValue {
        guard let timer else { return .object(["connected": .bool(false)]) }
        var result: [String: JsonValue] = ["connected": .bool(true), "running": .bool(timer.isRunning)]
        guard timer.isRunning else { return .object(result) }
        if let elapsed = timer.elapsed { result["elapsed"] = .string(elapsed) }
        if detail == .withTitles, let note = timer.note { result["note"] = .string(ConnectorText.clean(note)) }
        return .object(result)
    }
}
