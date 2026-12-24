import Foundation

struct VacationDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var startedAt: Date?
    var replied: [VacationRepliedEntry]
}

public struct VacationStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.vacation
    }

    public func load() -> VacationState {
        guard let data = FileManager.default.contents(atPath: filePath) else { return VacationState() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(VacationDocument.self, from: data), document.version <= VacationDocument.currentVersion
        else { return VacationState() }
        return VacationState(startedAt: document.startedAt, replied: document.replied)
    }

    public func save(_ state: VacationState) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = VacationDocument(version: VacationDocument.currentVersion, startedAt: state.startedAt, replied: state.replied)
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
