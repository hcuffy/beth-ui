import Foundation

struct FocusPendingDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var focusStartedAt: Date?
    var teamId: String?
    var entries: [FocusPendingEntry]
    var dismissedThrough: [String: String]?
    var handledChannelIds: [String]?
}

public struct FocusPendingStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.focusPending
    }

    public func load() -> FocusPendingState {
        guard let data = FileManager.default.contents(atPath: filePath) else { return FocusPendingState() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let document = try? decoder.decode(FocusPendingDocument.self, from: data), document.version <= FocusPendingDocument.currentVersion
        else { return FocusPendingState() }
        var state = FocusPendingState(focusStartedAt: document.focusStartedAt, teamId: document.teamId, entries: document.entries)
        state.dismissedThrough = document.dismissedThrough ?? [:]
        state.handledChannelIds = Set(document.handledChannelIds ?? [])
        return state
    }

    public func save(_ state: FocusPendingState) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = FocusPendingDocument(
            version: FocusPendingDocument.currentVersion, focusStartedAt: state.focusStartedAt, teamId: state.teamId,
            entries: state.entries, dismissedThrough: state.dismissedThrough.isEmpty ? nil : state.dismissedThrough,
            handledChannelIds: state.handledChannelIds.isEmpty ? nil : state.handledChannelIds.sorted())
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
