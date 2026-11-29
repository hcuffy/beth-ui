import Foundation

public enum HookInstallState: Sendable, Equatable {
    case notInstalled
    case installed
    case partial
    case unreadable(String)
}

public enum HookAction: Sendable, Equatable {
    case install
    case remove
}

public struct HookPlan: Sendable, Equatable {
    public let action: HookAction
    public let original: Data?
    public let before: String
    public let after: String
    public let diff: String
    public var changesAnything: Bool { before != after }
}

public enum HooksSettingsError: Error, Sendable, Equatable {
    case unreadable(String)
}

public struct HooksSettingsPlanner: Sendable {
    public static let events = ["SessionStart", "UserPromptSubmit", "PostToolUse", "Notification", "Stop", "SessionEnd"]
    public static let timeoutSeconds = 5

    private let command: String

    public init(command: String) {
        self.command = command
    }

    public func state(of data: Data?) -> HookInstallState {
        let root: [String: Any]
        do {
            root = try Self.parse(data)
        } catch {
            return .unreadable(error.reason)
        }
        guard let hooks = root["hooks"] as? [String: Any] else {
            return root["hooks"] == nil ? .notInstalled : .unreadable("\"hooks\" is not an object")
        }
        let present = Self.events.filter { containsOurHook(in: hooks[$0]) }.count
        if present == 0 { return .notInstalled }
        return present == Self.events.count ? .installed : .partial
    }

    public func plan(_ action: HookAction, for data: Data?) throws(HooksSettingsError) -> HookPlan {
        var root = try Self.parse(data)
        let before = Self.render(root)
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        if root["hooks"] != nil, root["hooks"] as? [String: Any] == nil {
            throw .unreadable("\"hooks\" is not an object")
        }
        for event in Self.events {
            hooks[event] = try update(hooks[event], event: event, action: action)
        }
        hooks = hooks.filter { !isEmpty($0.value) }
        if hooks.isEmpty { root["hooks"] = nil } else { root["hooks"] = hooks }
        let after = Self.render(root)
        return HookPlan(action: action, original: data, before: before, after: after, diff: TextDiff.render(before: before, after: after))
    }

    private func isEmpty(_ value: Any) -> Bool {
        (value as? [Any])?.isEmpty == true
    }

    private func update(_ value: Any?, event: String, action: HookAction) throws(HooksSettingsError) -> Any? {
        guard value == nil || value is [Any] else { throw .unreadable("hooks.\(event) is not a list") }
        var groups = value as? [Any] ?? []
        switch action {
        case .install:
            if !containsOurHook(in: groups) { groups.append(ourGroup(for: event)) }
        case .remove:
            groups = groups.compactMap { removingOurHook(from: $0) }
        }
        return groups.isEmpty && value == nil ? nil : groups
    }

    private func ourGroup(for event: String) -> [String: Any] {
        var group: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": Self.timeoutSeconds] as [String: Any]]]
        if event == "PostToolUse" { group["matcher"] = "*" }
        return group
    }

    private func isOurs(_ hook: Any) -> Bool {
        ((hook as? [String: Any])?["command"] as? String) == command
    }

    private func containsOurHook(in value: Any?) -> Bool {
        guard let groups = value as? [Any] else { return false }
        return groups.contains { group in
            ((group as? [String: Any])?["hooks"] as? [Any])?.contains(where: isOurs) == true
        }
    }

    private func removingOurHook(from group: Any) -> Any? {
        guard var object = group as? [String: Any], let hooks = object["hooks"] as? [Any] else { return group }
        let remaining = hooks.filter { !isOurs($0) }
        guard remaining.count != hooks.count else { return group }
        guard !remaining.isEmpty else { return nil }
        object["hooks"] = remaining
        return object
    }

    private static func parse(_ data: Data?) throws(HooksSettingsError) -> [String: Any] {
        guard let data, !data.isEmpty else { return [:] }
        guard let parsed = try? JSONSerialization.jsonObject(with: data) else { throw .unreadable("settings.json is not valid JSON") }
        guard let object = parsed as? [String: Any] else { throw .unreadable("settings.json is not a JSON object") }
        return object
    }

    private static func render(_ root: [String: Any]) -> String {
        let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? JSONSerialization.data(withJSONObject: root, options: options) else { return "{}" }
        return String(decoding: data, as: UTF8.self) + "\n"
    }
}

extension HooksSettingsError {
    var reason: String {
        switch self {
        case .unreadable(let message): message
        }
    }
}
