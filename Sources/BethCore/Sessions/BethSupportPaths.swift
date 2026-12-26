import Foundation

public struct BethSupportPaths: Sendable, Equatable {
    public let directory: String

    public init(directory: String = BethSupportPaths.defaultDirectory) {
        self.directory = directory
    }

    public static var defaultDirectory: String {
        NSHomeDirectory() + "/Library/Application Support/Beth"
    }

    public var hookScript: String { directory + "/hook.sh" }
    public var events: String { directory + "/events.tsv" }
    public var customAccounts: String { directory + "/custom-accounts.json" }
    public var confirmedCommands: String { directory + "/confirmed-commands.json" }
    public var taskSeen: String { directory + "/task-seen.json" }
    public var inboxTriage: String { directory + "/inbox-triage.json" }
    public var localTasks: String { directory + "/local-tasks.json" }
    public var connectorLog: String { directory + "/connector-log.json" }
    public var mcpWidgets: String { directory + "/mcp-widgets.json" }
    public var insights: String { directory + "/insights.json" }
    public var slackSeen: String { directory + "/slack-seen.json" }
    public var focusPending: String { directory + "/focus-pending.json" }
    public var vacation: String { directory + "/vacation.json" }
    public var instanceLock: String { directory + "/instance.lock" }
    public var helperSocket: String { directory + "/beth.sock" }
    public var rotatedEvents: String { directory + "/events.1.tsv" }
    public var taskFirstSeen: String { directory + "/task-first-seen.json" }
    public var runMarker: String { directory + "/running" }
    public var updates: String { directory + "/updates" }
    public var metricKitDiagnostics: String { directory + "/metrickit-diagnostics.json" }

    public var hookCommand: String {
        HookCommand.quoted(hookScript)
    }
}

public enum HookCommand {
    public static func quoted(_ path: String) -> String {
        var escaped = ""
        for character in path {
            if "\\\"$`".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return "\"" + escaped + "\""
    }
}
