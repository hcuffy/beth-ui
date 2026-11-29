import Foundation

public struct ExecutableResolver: Sendable {
    public static let fallbackDirectories = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]

    private let searchDirectories: [String]

    public init(searchDirectories: [String]? = nil) {
        if let searchDirectories {
            self.searchDirectories = searchDirectories
        } else {
            let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
            let fromPath = path.split(separator: ":").map(String.init)
            self.searchDirectories = fromPath + Self.fallbackDirectories.filter { !fromPath.contains($0) }
        }
    }

    public var pathValue: String {
        searchDirectories.joined(separator: ":")
    }

    public func resolve(_ command: String) -> String? {
        let manager = FileManager.default
        if command.hasPrefix("/") {
            return manager.isExecutableFile(atPath: command) ? command : nil
        }
        guard !command.contains("/") else { return nil }
        for directory in searchDirectories {
            let candidate = (directory as NSString).appendingPathComponent(command)
            var isDirectory: ObjCBool = false
            if manager.fileExists(atPath: candidate, isDirectory: &isDirectory), !isDirectory.boolValue,
                manager.isExecutableFile(atPath: candidate)
            {
                return candidate
            }
        }
        return nil
    }
}
