import Foundation

public enum ConflictDocumentKind: Sendable, Equatable {
    case text
    case binary
    case oversized
    case deletedByUs
    case deletedByThem
    case symbolicLink
    case submodule
    case unreadable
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

    public var isWholeFileOnly: Bool {
        switch kind {
        case .binary, .oversized, .symbolicLink, .submodule: true
        case .text, .deletedByUs, .deletedByThem, .unreadable: false
        }
    }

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
        if file.hasStage(mode: UnmergedStage.submoduleMode) {
            return ConflictDocument(path: file.path, kind: .submodule)
        }
        if file.hasStage(mode: UnmergedStage.symbolicLinkMode) {
            return ConflictDocument(path: file.path, kind: .symbolicLink)
        }
        return await loadText(file, repositoryPath: repositoryPath)
    }

    private func loadText(_ file: UnmergedFile, repositoryPath: String) async -> ConflictDocument {
        for stage in file.stages.keys {
            if let size = await queries.stageSize(path: repositoryPath, stage: stage, file: file.path), size > ConflictDocument.maximumTextBytes {
                return ConflictDocument(path: file.path, kind: .oversized)
            }
        }
        var texts: [Int: String] = [:]
        for stage in file.stages.keys.sorted() {
            guard let data = await queries.stageContents(path: repositoryPath, stage: stage, file: file.path) else {
                return ConflictDocument(path: file.path, kind: .unreadable)
            }
            guard let text = String(validating: data, as: UTF8.self), !ConflictDocument.isBinary(text) else {
                return ConflictDocument(path: file.path, kind: .binary)
            }
            texts[stage] = text
        }
        return ConflictDocument(path: file.path, kind: .text, base: texts[1] ?? "", ours: texts[2] ?? "", theirs: texts[3] ?? "")
    }

    private func loadDeleteModify(_ file: UnmergedFile, repositoryPath: String) async -> ConflictDocument {
        let survivingStage = file.kind == .deletedByUs ? 3 : 2
        let kind: ConflictDocumentKind = file.kind == .deletedByUs ? .deletedByUs : .deletedByThem
        guard file.stages[survivingStage]?.mode != UnmergedStage.submoduleMode else {
            return ConflictDocument(path: file.path, kind: kind)
        }
        guard let data = await queries.stageContents(path: repositoryPath, stage: survivingStage, file: file.path) else {
            return ConflictDocument(path: file.path, kind: .unreadable)
        }
        let contents = String(validating: data, as: UTF8.self) ?? ""
        return ConflictDocument(
            path: file.path, kind: kind, ours: survivingStage == 2 ? contents : "", theirs: survivingStage == 3 ? contents : "")
    }
}
