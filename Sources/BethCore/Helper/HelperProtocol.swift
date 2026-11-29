import Foundation

public enum HelperLimits {
    public static let protocolVersion = 1
    public static let maximumRequestBytes = 16 * 1024
    public static let maximumResponseBytes = 256 * 1024
    public static let maximumArgumentLength = 200
    public static let maximumConnections = 4
    public static let serverReadTimeoutSeconds = 5
    public static let clientReadTimeoutSeconds = 90
}

public struct HelperRequest: Codable, Equatable, Sendable {
    public var version: Int
    public var command: String
    public var arguments: [String]

    public init(command: String, arguments: [String] = [], version: Int = HelperLimits.protocolVersion) {
        self.version = version
        self.command = command
        self.arguments = arguments
    }
}

public struct HelperResponse: Codable, Equatable, Sendable {
    public var ok: Bool
    public var lines: [String]?
    public var error: String?

    public init(ok: Bool, lines: [String]? = nil, error: String? = nil) {
        self.ok = ok
        self.lines = lines
        self.error = error
    }

    public static func success(_ lines: [String]) -> HelperResponse {
        HelperResponse(ok: true, lines: lines)
    }

    public static func failure(_ message: String) -> HelperResponse {
        HelperResponse(ok: false, error: message)
    }
}

public enum HelperError: Error, Equatable, Sendable {
    case requestTooLarge
    case invalidRequest
    case unsupportedVersion(Int)
    case unknownCommand(String)
    case wrongArgumentCount(usage: String)
    case argumentTooLong
    case controlCharacter
    case emptyArgument

    public var message: String {
        switch self {
        case .requestTooLarge: "The request is too large."
        case .invalidRequest: "The request is not valid."
        case .unsupportedVersion(let version): "Protocol version \(version) is not supported. Update Beth or the beth command."
        case .unknownCommand(let name): "Unknown command \"\(ControlCharacterSanitizer.singleLine(String(name.prefix(40))))\". Run beth help."
        case .wrongArgumentCount(let usage): "Wrong number of arguments. Usage: \(usage)"
        case .argumentTooLong: "An argument is longer than \(HelperLimits.maximumArgumentLength) characters."
        case .controlCharacter: "An argument contains a control character."
        case .emptyArgument: "An argument is empty."
        }
    }
}

public enum HelperTimerAction: Equatable, Sendable {
    case status
    case start(identifier: String)
    case stop
}

public enum HelperCommand: Equatable, Sendable {
    case agents
    case tasks
    case start(identifier: String)
    case jump(name: String)
    case timer(HelperTimerAction)
    case slack
    case open(project: String)

    public static func parse(_ request: HelperRequest) throws(HelperError) -> HelperCommand {
        guard request.version == HelperLimits.protocolVersion else { throw .unsupportedVersion(request.version) }
        let arguments = request.arguments
        try validate(arguments)
        switch request.command {
        case "agents": try requireCount(arguments, 0, "beth agents"); return .agents
        case "tasks": try requireCount(arguments, 0, "beth tasks"); return .tasks
        case "slack": try requireCount(arguments, 0, "beth slack"); return .slack
        case "start": try requireCount(arguments, 1, "beth start <ID>"); return .start(identifier: arguments[0])
        case "jump": try requireCount(arguments, 1, "beth jump <name>"); return .jump(name: arguments[0])
        case "open": try requireCount(arguments, 1, "beth open <project>"); return .open(project: arguments[0])
        case "timer": return .timer(try timerAction(arguments))
        default: throw .unknownCommand(request.command)
        }
    }

    public static func validate(_ arguments: [String]) throws(HelperError) {
        for argument in arguments {
            guard !argument.isEmpty else { throw .emptyArgument }
            guard argument.count <= HelperLimits.maximumArgumentLength else { throw .argumentTooLong }
            guard !argument.unicodeScalars.contains(where: isControl) else { throw .controlCharacter }
        }
    }

    private static func timerAction(_ arguments: [String]) throws(HelperError) -> HelperTimerAction {
        let usage = "beth timer [start <ID> | stop]"
        switch arguments.first {
        case nil: return .status
        case "stop": try requireCount(arguments, 1, usage); return .stop
        case "start": try requireCount(arguments, 2, usage); return .start(identifier: arguments[1])
        default: throw .wrongArgumentCount(usage: usage)
        }
    }

    private static func requireCount(_ arguments: [String], _ count: Int, _ usage: String) throws(HelperError) {
        guard arguments.count == count else { throw .wrongArgumentCount(usage: usage) }
    }

    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || scalar.value == 0x7F || (0x80...0x9F).contains(scalar.value)
    }
}
