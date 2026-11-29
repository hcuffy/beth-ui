import Foundation

public enum McpToolRisk: Equatable, Sendable {
    case readOnly
    case write
    case destructive

    public var needsConfirmation: Bool { self != .readOnly }

    private static let destructiveWords: Set<String> = [
        "delete", "remove", "drop", "destroy", "purge", "erase", "wipe", "truncate", "kill", "revoke", "reset", "force",
        "uninstall", "clear", "terminate", "disable", "overwrite", "replace",
    ]
    private static let writePrefixes = [
        "save_", "create_", "update_", "set_", "write_", "add_", "post_", "put_", "patch_", "send_", "move_", "merge_", "push_", "start_",
        "stop_", "cancel_", "archive_", "run_", "execute_", "exec_", "edit_", "insert_", "upload_", "publish_", "deploy_", "reply_", "comment_",
        "approve_", "invite_", "assign_", "close_", "rename_", "upsert_", "modify_", "trigger_",
    ]

    public static func classify(_ descriptor: McpToolDescriptor) -> McpToolRisk {
        let name = strippedName(descriptor.name)
        let words = words(in: name)
        let lowered = name.lowercased()
        let isDestructive = words.contains { destructiveWords.contains($0) } || destructiveWords.contains { lowered.hasPrefix($0) }
        if descriptor.annotations?.destructiveHint == true || isDestructive { return .destructive }
        let looksWriting = writePrefixes.contains { lowered.hasPrefix($0) } || words.first.map { writePrefixes.contains($0 + "_") } == true
        if descriptor.annotations?.readOnlyHint == true, !looksWriting { return .readOnly }
        return .write
    }

    private static func strippedName(_ name: String) -> String {
        guard let range = name.range(of: "__", options: .backwards) else { return name }
        return String(name[range.upperBound...])
    }

    private static func words(in name: String) -> [String] {
        var words: [String] = []
        var current = ""
        var previousWasLower = false
        for character in name {
            guard character.isLetter || character.isNumber else {
                if !current.isEmpty { words.append(current.lowercased()) }
                current = ""
                previousWasLower = false
                continue
            }
            if character.isUppercase, previousWasLower, !current.isEmpty {
                words.append(current.lowercased())
                current = ""
            }
            current.append(character)
            previousWasLower = character.isLowercase
        }
        if !current.isEmpty { words.append(current.lowercased()) }
        return words
    }
}
