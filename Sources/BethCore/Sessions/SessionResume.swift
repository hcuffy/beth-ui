import Foundation

public enum SessionResumeError: Error, Sendable, Equatable {
    case invalidSessionId
    case unknownConfigDirectory
    case readOnlyConfigDirectory
    case unreadableTranscript

    public var message: String {
        switch self {
        case .invalidSessionId: "This session has an invalid ID and cannot be resumed."
        case .unknownConfigDirectory: "This session belongs to a Claude config folder Beth does not know."
        case .readOnlyConfigDirectory:
            "This session belongs to a config folder found only in a running process. Beth lists it but does not resume it."
        case .unreadableTranscript: "Beth cannot read this transcript, so it cannot resume the session."
        }
    }
}

public struct SessionResumeRequest: Sendable {
    public let session: IndexedSession
    public let knownConfigs: [ConfigDirectory]
    public let isFork: Bool

    public init(session: IndexedSession, knownConfigs: [ConfigDirectory], isFork: Bool) {
        self.session = session
        self.knownConfigs = knownConfigs
        self.isFork = isFork
    }
}

public enum SessionResume {
    public static let resumeScript = "claude --resume \"$1\"; exec \"$SHELL\" -l"
    public static let forkScript = "claude --resume \"$1\" --fork-session; exec \"$SHELL\" -l"
    public static let configEnvironmentName = "CLAUDE_CONFIG_DIR"

    public static func tabRequest(_ request: SessionResumeRequest, homeDirectory: String = NSHomeDirectory()) throws(SessionResumeError)
        -> TerminalTabRequest
    {
        guard SessionIdentifier.isValid(request.session.id) else { throw .invalidSessionId }
        guard !request.session.summary.isUnreadable else { throw .unreadableTranscript }
        guard !request.session.config.isReadOnly else { throw .readOnlyConfigDirectory }
        guard request.knownConfigs.contains(request.session.config) else { throw .unknownConfigDirectory }
        let command = TerminalLaunchCommand(script: request.isFork ? forkScript : resumeScript, arguments: [request.session.id])
        var isDirectory: ObjCBool = false
        let cwd = request.session.summary.cwd
        let exists = !cwd.isEmpty && FileManager.default.fileExists(atPath: cwd, isDirectory: &isDirectory) && isDirectory.boolValue
        let environment = request.session.config.isDefault ? [:] : [configEnvironmentName: request.session.config.path]
        return TerminalTabRequest(workingDirectory: exists ? cwd : homeDirectory, launchCommand: command, environment: environment)
    }
}
