import Foundation

struct InsightT3ArgumentError: Error, Equatable {
    var message: String
}

extension InsightT3ReadRequest {
    static let maximumByteBudget = 1 << 30
    static let maximumBusyTimeoutMilliseconds: Int32 = 5000

    var commandArguments: [String] {
        [
            "--database", path, "--since", String(Int(since.timeIntervalSince1970)), "--byte-budget", String(byteBudget),
            "--busy-timeout", String(busyTimeoutMilliseconds),
        ]
    }

    init(commandArguments arguments: [String]) throws(InsightT3ArgumentError) {
        let values = try Self.values(of: arguments)
        guard let path = values["--database"], path.hasPrefix("/"), !path.contains("\0") else {
            throw InsightT3ArgumentError(message: "--database needs an absolute path.")
        }
        guard let since = values["--since"].flatMap({ TimeInterval($0) }), since.isFinite, since >= 0 else {
            throw InsightT3ArgumentError(message: "--since needs seconds since 1970.")
        }
        guard let budget = values["--byte-budget"].flatMap({ Int($0) }), (0...Self.maximumByteBudget).contains(budget) else {
            throw InsightT3ArgumentError(message: "--byte-budget needs a whole number up to \(Self.maximumByteBudget).")
        }
        guard let timeout = values["--busy-timeout"].flatMap({ Int32($0) }), (0...Self.maximumBusyTimeoutMilliseconds).contains(timeout) else {
            throw InsightT3ArgumentError(message: "--busy-timeout needs milliseconds up to \(Self.maximumBusyTimeoutMilliseconds).")
        }
        self.init(path: path, since: Date(timeIntervalSince1970: since), byteBudget: budget, busyTimeoutMilliseconds: timeout)
    }

    private static func values(of arguments: [String]) throws(InsightT3ArgumentError) -> [String: String] {
        let known: Set<String> = ["--database", "--since", "--byte-budget", "--busy-timeout"]
        var values: [String: String] = [:]
        var index = 0
        while index < arguments.count {
            let flag = arguments[index]
            guard known.contains(flag), values[flag] == nil, index + 1 < arguments.count else {
                throw InsightT3ArgumentError(message: "Unexpected or repeated argument \(ControlCharacterSanitizer.singleLine(flag)).")
            }
            values[flag] = arguments[index + 1]
            index += 2
        }
        return values
    }
}
