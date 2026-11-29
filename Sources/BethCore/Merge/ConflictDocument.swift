import Foundation

public enum ConflictDocumentKind: Sendable, Equatable {
    case text
    case binary
    case oversized
    case deletedByUs
    case deletedByThem
}

public struct ConflictDocument: Sendable, Equatable {
    public static let maximumTextBytes = 2 * 1024 * 1024
    public static let binaryProbeBytes = 8 * 1024

    public let path: String
    public let kind: ConflictDocumentKind
    public let base: String
    public let ours: String
    public let theirs: String

    public init(path: String, kind: ConflictDocumentKind, base: String = "", ours: String = "", theirs: String = "") {
        self.path = path
        self.kind = kind
        self.base = base
        self.ours = ours
        self.theirs = theirs
    }

    public var isMergeable: Bool { kind == .text }

    public static func isBinary(_ text: String) -> Bool {
        text.utf8.prefix(binaryProbeBytes).contains(0)
    }
}

public struct ConflictDocumentLoader: Sendable {
    private let queries: GitRepositoryQueries

    public init(queries: GitRepositoryQueries) {
        self.queries = queries
    }

    public func load(_ file: UnmergedFile, repositoryPath: String) async -> ConflictDocument {
        switch file.kind {
        case .deletedByUs, .deletedByThem:
            return await loadDeleteModify(file, repositoryPath: repositoryPath)
        case .bothModified, .bothAdded:
            break
        }
        for stage in [1, 2, 3] {
            if let size = await queries.stageSize(path: repositoryPath, stage: stage, file: file.path), size > ConflictDocument.maximumTextBytes {
                return ConflictDocument(path: file.path, kind: .oversized)
            }
        }
        let base = file.kind == .bothAdded ? "" : await queries.stageContents(path: repositoryPath, stage: 1, file: file.path) ?? ""
        let ours = await queries.stageContents(path: repositoryPath, stage: 2, file: file.path) ?? ""
        let theirs = await queries.stageContents(path: repositoryPath, stage: 3, file: file.path) ?? ""
        if [base, ours, theirs].contains(where: ConflictDocument.isBinary) {
            return ConflictDocument(path: file.path, kind: .binary)
        }
        return ConflictDocument(path: file.path, kind: .text, base: base, ours: ours, theirs: theirs)
    }

    private func loadDeleteModify(_ file: UnmergedFile, repositoryPath: String) async -> ConflictDocument {
        let survivingStage = file.kind == .deletedByUs ? 3 : 2
        let kind: ConflictDocumentKind = file.kind == .deletedByUs ? .deletedByUs : .deletedByThem
        let contents = await queries.stageContents(path: repositoryPath, stage: survivingStage, file: file.path) ?? ""
        return ConflictDocument(
            path: file.path, kind: kind, ours: survivingStage == 2 ? contents : "", theirs: survivingStage == 3 ? contents : "")
    }
}
