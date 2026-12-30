import Foundation

struct VacationDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var startedAt: Date?
    var replied: [VacationRepliedEntry]
    var attempted: [String]?
}

public struct VacationStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.vacation
    }

    var path: String { filePath }

    private func document() throws(StoredFileProblem) -> VacationDocument? {
        try StoredFile.read(VacationDocument.self, at: filePath, currentVersion: VacationDocument.currentVersion)
    }

    public func load() throws(StoredFileProblem) -> VacationState {
        guard let document = try document() else { return VacationState() }
        var state = VacationState(startedAt: document.startedAt, replied: document.replied)
        state.attemptedKeys = Set(document.attempted ?? [])
        return state
    }

    public func save(_ state: VacationState) throws {
        _ = try self.document()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = VacationDocument(
            version: VacationDocument.currentVersion, startedAt: state.startedAt, replied: state.replied,
            attempted: state.attemptedKeys.isEmpty ? nil : state.attemptedKeys.sorted())
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
