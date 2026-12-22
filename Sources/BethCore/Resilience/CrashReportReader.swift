import Foundation

public struct CrashReport: Equatable, Identifiable, Sendable {
    public let summary: CrashSummary
    public let fileURL: URL

    public var id: String { summary.incidentId }
}

public struct CrashReportReader: Sendable {
    static let maximumFileSize = 8 * 1024 * 1024
    static let reportLimit = 20
    public static let defaultAge: TimeInterval = 30 * 24 * 60 * 60

    private let directory: URL
    private let parser: IpsParser

    public init(directory: URL = CrashReportReader.defaultDirectory, parser: IpsParser = IpsParser()) {
        self.directory = directory
        self.parser = parser
    }

    public static var defaultDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Logs/DiagnosticReports")
    }

    public static func defaultCutoff(journal: LaunchJournal = LaunchJournal(), now: Date = Date()) -> Date {
        let oldestLaunch = (try? journal.load())?.first?.startedAt
        return oldestLaunch ?? now.addingTimeInterval(-defaultAge)
    }

    public func reports(since cutoff: Date) -> [CrashReport] {
        let folders = [directory, directory.appendingPathComponent("Retired")]
        var seen: Set<String> = []
        let found = folders.flatMap { files(in: $0, since: cutoff) }.compactMap { report(at: $0) }
        return Array(
            found.sorted { $0.summary.timestamp > $1.summary.timestamp }.filter { seen.insert($0.id).inserted }.prefix(Self.reportLimit))
    }

    private func files(in folder: URL, since cutoff: Date) -> [URL] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        let contents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        return contents.filter { file in
            let name = file.lastPathComponent
            guard name.hasPrefix("Beth-"), name.hasSuffix(".ips") else { return false }
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { return false }
            guard let modified = values.contentModificationDate, let size = values.fileSize else { return false }
            return modified >= cutoff && size <= Self.maximumFileSize
        }
    }

    private func report(at file: URL) -> CrashReport? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        guard let summary = parser.parse(data, fallbackDate: modified) else { return nil }
        return CrashReport(summary: summary, fileURL: file)
    }
}
