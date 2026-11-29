import Foundation

public protocol InsightFileSystem: Sendable {
    func entryNames(inDirectory path: String) -> [String]
    func isDirectory(at path: String) -> Bool
    func modificationDate(at path: String) -> Date?
    func fileSize(at path: String) -> Int?
    func readFile(at path: String, maximumBytes: Int) -> Data?
    func resolvedPath(of path: String) -> String
}

public struct RealInsightFileSystem: InsightFileSystem {
    public init() {}

    public func entryNames(inDirectory path: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
    }

    public func isDirectory(at path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    public func modificationDate(at path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    public func fileSize(at path: String) -> Int? {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.intValue
    }

    public func resolvedPath(of path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }

    public func readFile(at path: String, maximumBytes: Int) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: maximumBytes)
    }
}
