import Foundation

public struct RunMarker: Sendable {
    private let directory: String
    private let path: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        path = paths.runMarker
    }

    public var isPresent: Bool { FileManager.default.fileExists(atPath: path) }

    public func start() {
        try? FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        _ = FileManager.default.createFile(atPath: path, contents: nil)
    }

    public func finish() {
        try? FileManager.default.removeItem(atPath: path)
    }
}
