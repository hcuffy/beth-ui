import Foundation

struct FocusPendingDocument: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var focusStartedAt: Date?
    var teamId: String?
    var entries: [FocusPendingEntry]
    var dismissedThrough: [String: String]?
    var handledChannelIds: [String]?
    var attempts: [String: FocusSendAttempt]?
}

public struct FocusPendingStorage: Sendable {
    private let directory: String
    private let filePath: String

    public init(paths: BethSupportPaths = BethSupportPaths()) {
        directory = paths.directory
        filePath = paths.focusPending
    }

    var path: String { filePath }

    private func document() throws(StoredFileProblem) -> FocusPendingDocument? {
        try StoredFile.read(FocusPendingDocument.self, at: filePath, currentVersion: FocusPendingDocument.currentVersion)
    }

    public func load() throws(StoredFileProblem) -> FocusPendingState {
        guard let document = try document() else { return FocusPendingState() }
        var state = FocusPendingState(focusStartedAt: document.focusStartedAt, teamId: document.teamId, entries: document.entries)
        state.dismissedThrough = document.dismissedThrough ?? [:]
        state.handledChannelIds = Set(document.handledChannelIds ?? [])
        state.attempts = document.attempts ?? [:]
        return state
    }

    public func save(_ state: FocusPendingState) throws {
        _ = try self.document()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let document = FocusPendingDocument(
            version: FocusPendingDocument.currentVersion, focusStartedAt: state.focusStartedAt, teamId: state.teamId,
            entries: state.entries, dismissedThrough: state.dismissedThrough.isEmpty ? nil : state.dismissedThrough,
            handledChannelIds: state.handledChannelIds.isEmpty ? nil : state.handledChannelIds.sorted(),
            attempts: state.attempts.isEmpty ? nil : state.attempts)
        let data = try encoder.encode(document)
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory) {
            try manager.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try data.write(to: URL(fileURLWithPath: filePath), options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: filePath)
    }
}
