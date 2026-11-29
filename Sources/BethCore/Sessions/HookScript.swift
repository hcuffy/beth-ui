import Foundation

public enum HookScript {
    public static let supportDirectoryVariable = "BETH_SUPPORT_DIR"

    public static let contents = """
        #!/bin/sh
        umask 077
        support="${BETH_SUPPORT_DIR:-$HOME/Library/Application Support/Beth}"
        mkdir -p "$support" 2>/dev/null
        input=$(cat)
        field() {
            printf '%s' "$input" | /usr/bin/plutil -extract "$1" raw -o - - 2>/dev/null | tr -d '[:cntrl:]'
        }
        event=$(field hook_event_name)
        session=$(field session_id)
        kind=$(field notification_type)
        transcript=$(field transcript_path)
        printf '%s\\t%s\\t%s\\t%s\\t%s\\n' "$(date +%s)" "$event" "$session" "$kind" "$transcript" >> "$support/events.tsv" 2>/dev/null
        exit 0

        """

    public static func install(at paths: BethSupportPaths) throws {
        let manager = FileManager.default
        try manager.createDirectory(atPath: paths.directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: paths.directory)
        if let existing = try? String(contentsOfFile: paths.hookScript, encoding: .utf8), existing == contents {
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: paths.hookScript)
            return
        }
        try Data(contents.utf8).write(to: URL(fileURLWithPath: paths.hookScript), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: paths.hookScript)
    }
}
