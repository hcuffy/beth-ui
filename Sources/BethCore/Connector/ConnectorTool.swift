import Foundation

public enum ConnectorDetail: String, CaseIterable, Identifiable, Sendable {
    case countsOnly
    case withTitles

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .countsOnly: "Counts only"
        case .withTitles: "With titles"
        }
    }
}

public struct ConnectorTool: Equatable, Identifiable, Sendable {
    public var name: String
    public var title: String
    public var description: String
    public var isWrite: Bool
    public var inputSchema: JsonValue

    public var id: String { name }

    public init(name: String, title: String, description: String, isWrite: Bool, inputSchema: JsonValue = ConnectorTool.emptySchema) {
        self.name = name
        self.title = title
        self.description = description
        self.isWrite = isWrite
        self.inputSchema = inputSchema
    }

    public static let emptySchema = JsonValue.object([
        "type": .string("object"), "properties": .object([:]), "additionalProperties": .bool(false),
    ])

    public var isEnabledByDefault: Bool { !isWrite }

    var descriptor: JsonValue {
        .object([
            "name": .string(name),
            "title": .string(title),
            "description": .string(description),
            "inputSchema": inputSchema,
            "annotations": .object(["title": .string(title), "readOnlyHint": .bool(!isWrite)]),
        ])
    }
}

public enum ConnectorTools {
    public static let getAgentStatus = ConnectorTool(
        name: "get_agent_status", title: "Get agent status",
        description:
            "Live Claude Code sessions on this Mac. Counts only: the number of sessions per status. With titles: title, project folder, branch and status of each session. The detail is set in Beth.",
        isWrite: false)

    public static let listToday = ConnectorTool(
        name: "list_today", title: "List today",
        description: "A summary of today: meetings, Inbox counts and the running timer. How much detail it gives is set in Beth.", isWrite: false)

    public static let addTask = ConnectorTool(
        name: "add_task", title: "Add task",
        description: "Adds a task to Beth's local task list on this Mac. The user approves every call in Beth.", isWrite: true,
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "title": .object(["type": .string("string"), "maxLength": .number(Double(ConnectorLimits.addTaskTitleSchemaLimit))]),
                "note": .object(["type": .string("string"), "maxLength": .number(Double(ConnectorLimits.addTaskNoteSchemaLimit))]),
            ]),
            "required": .array([.string("title")]),
            "additionalProperties": .bool(false),
        ]))

    public static let all = [listToday, getAgentStatus, addTask]

    public static func tool(named name: String) -> ConnectorTool? {
        all.first { $0.name == name }
    }
}

public struct ConnectorRuntimeConfig: Equatable, Sendable {
    public var enabledTools: Set<String>
    public var todayDetail: ConnectorDetail
    public var allowedOrigins: Set<String>

    public init(enabledTools: Set<String>, todayDetail: ConnectorDetail, allowedOrigins: Set<String>) {
        self.enabledTools = enabledTools
        self.todayDetail = todayDetail
        self.allowedOrigins = allowedOrigins
    }
}
