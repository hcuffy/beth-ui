import Foundation

public struct CrashReportSeenStore: Sendable {
    static let currentVersion = 1
    static let idLimit = 200

    private struct Document: Codable {
        var version: Int
        var incidentIds: [String]
    }

    private let url: URL

    public init(url: URL = CrashReportSeenStore.defaultURL) {
        self.url = url
    }

    public static var defaultURL: URL {
        URL(fileURLWithPath: BethSupportPaths.defaultDirectory).appendingPathComponent("crash-reports-seen.json")
    }

    public func seenIds() -> [String] {
        guard let data = FileManager.default.contents(atPath: url.path),
            let document = try? JSONDecoder().decode(Document.self, from: data),
            document.version <= Self.currentVersion
        else { return [] }
        return document.incidentIds
    }

    public func takeUnseen(_ reports: [CrashReport]) -> CrashReport? {
        let known = seenIds()
        let unseen = reports.filter { !known.contains($0.id) }
        guard let newest = unseen.max(by: { $0.summary.timestamp < $1.summary.timestamp }) else { return nil }
        guard save(known + unseen.map(\.id)) else { return nil }
        return newest
    }

    private func save(_ ids: [String]) -> Bool {
        let manager = FileManager.default
        let temporaryPath = url.path + ".tmp"
        let document = Document(version: Self.currentVersion, incidentIds: Array(ids.suffix(Self.idLimit)))
        guard let data = try? JSONEncoder().encode(document) else { return false }
        try? manager.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? manager.removeItem(atPath: temporaryPath)
        guard manager.createFile(atPath: temporaryPath, contents: data, attributes: [.posixPermissions: 0o600]),
            rename(temporaryPath, url.path) == 0
        else {
            try? manager.removeItem(atPath: temporaryPath)
            return false
        }
        return true
    }
}
