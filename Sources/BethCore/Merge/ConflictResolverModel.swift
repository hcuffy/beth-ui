import Foundation
import Observation

public enum ConflictFileStatus: Sendable, Equatable {
    case unresolved
    case resolved
    case binary
}

public struct ConflictEntry: Sendable, Equatable, Identifiable {
    public let file: UnmergedFile
    public var document: ConflictDocument?
    public var isResolved = false

    public var id: String { file.path }

    public var status: ConflictFileStatus {
        if isResolved {
            return .resolved
        }
        return document.map { $0.kind == .binary || $0.kind == .oversized } == true ? .binary : .unresolved
    }
}

public struct ConflictResolverEnvironment {
    public let service: ConflictResolverService
    public let settings: AppSettings
    public let aiService: AIResolveService
    public let repositoryProvider: @MainActor () -> GitRepository?
    public let onChanged: @MainActor (String) async -> Void

    public init(
        service: ConflictResolverService, settings: AppSettings, aiService: AIResolveService,
        repositoryProvider: @escaping @MainActor () -> GitRepository?, onChanged: @escaping @MainActor (String) async -> Void
    ) {
        self.service = service
        self.settings = settings
        self.aiService = aiService
        self.repositoryProvider = repositoryProvider
        self.onChanged = onChanged
    }
}

public enum AIResolveState: Equatable {
    case idle
    case running
    case failed(String)
}

@MainActor
@Observable
public final class ConflictResolverModel {
    public let repositoryPath: String
    public private(set) var entries: [ConflictEntry] = []
    public internal(set) var sessions: [String: MergeSession] = [:]
    public private(set) var operation: RepositoryOperation?
    public private(set) var labels = ConflictLabels.plain
    public private(set) var isLoading = true
    public private(set) var refusal: String?
    public private(set) var isWorking = false
    public private(set) var statusMessage: GitActionOutcome?
    public private(set) var focusedChunk: Int?
    public private(set) var scrollRequest = 0
    public internal(set) var aiState = AIResolveState.idle
    public internal(set) var aiConfirmation: AIResolveSummary?
    public private(set) var filesWithoutApplyConfirmation: Set<String> = []
    public var selectedPath: String?

    @ObservationIgnored let environment: ConflictResolverEnvironment
    @ObservationIgnored var aiTask: Task<Void, Never>?

    public init(repositoryPath: String, environment: ConflictResolverEnvironment) {
        self.repositoryPath = repositoryPath
        self.environment = environment
    }

    public var selectedEntry: ConflictEntry? { entries.first { $0.id == selectedPath } }
    public var session: MergeSession? { selectedPath.flatMap { sessions[$0] } }
    public var document: ConflictDocument? { selectedEntry?.document }
    public var allResolved: Bool { !entries.isEmpty && entries.allSatisfy { $0.isResolved } }
    public var canFinish: Bool { allResolved && operation != nil }
    public var unresolvedCount: Int { session?.unresolvedConflictCount ?? 0 }
    public var resultHasMarkers: Bool { session.map { ConflictMarkers.containsMarkers(in: $0.resultText) } ?? false }

    public func load() async {
        isLoading = true
        let queries = environment.service.queries
        let repository = environment.repositoryProvider()
        refusal = await environment.service.actions.writeRefusal(path: repositoryPath)
        guard refusal == nil else {
            operation = nil
            entries = []
            selectedPath = nil
            isLoading = false
            return
        }
        operation = RepositoryOperationDetector.detect(repositoryPath: repositoryPath)
        if let operation {
            let reader = ConflictContextReader(queries: queries)
            let context = await reader.read(repositoryPath: repositoryPath, operation: operation, currentBranch: repository?.currentBranch ?? "HEAD")
            labels = ConflictLabels.make(context)
        }
        let unmerged = await queries.unmergedFiles(path: repositoryPath)
        let loader = ConflictDocumentLoader(queries: queries)
        var loaded: [ConflictEntry] = []
        for file in unmerged {
            var entry = ConflictEntry(file: file)
            let document = await loader.load(file, repositoryPath: repositoryPath)
            entry.document = document
            if document.isMergeable, sessions[file.path] == nil {
                sessions[file.path] = MergeSession(base: document.base, ours: document.ours, theirs: document.theirs)
            }
            loaded.append(entry)
        }
        let finished = entries.filter { old in old.isResolved && !loaded.contains { $0.id == old.id } }
        entries = loaded + finished
        if selectedEntry == nil {
            selectedPath = entries.first { !$0.isResolved }?.id ?? entries.first?.id
        }
        focusedChunk = nil
        isLoading = false
    }

    public func select(_ path: String) {
        selectedPath = path
        focusedChunk = nil
    }

    public func mutateSession(_ change: (inout MergeSession) -> Void) {
        guard let path = selectedPath, var current = sessions[path] else { return }
        change(&current)
        sessions[path] = current
    }

    public func goToNextConflict() {
        focus(session?.nextUnresolvedConflict(after: focusedChunk))
    }

    public func goToPreviousConflict() {
        focus(session?.previousUnresolvedConflict(before: focusedChunk))
    }

    public func focus(_ chunk: Int?) {
        guard let chunk else { return }
        focusedChunk = chunk
        scrollRequest += 1
    }

    public func applyCurrentFile() async {
        guard let entry = selectedEntry, let session, let repository = environment.repositoryProvider() else { return }
        await perform { await self.environment.service.applyResult(session.resultText, file: entry.id, in: repository) }
    }

    public var needsApplyConfirmation: Bool {
        guard let path = selectedPath else { return false }
        return !filesWithoutApplyConfirmation.contains(path)
    }

    public var applyConfirmationText: String {
        let backup = environment.service.backups.displayPath(forRepositoryPath: repositoryPath)
        return "Write \(selectedPath ?? "this file") and stage it with git add? A backup is saved to \(backup)/."
    }

    public func skipApplyConfirmation(for path: String) {
        filesWithoutApplyConfirmation.insert(path)
    }

    public func resolveWholeFile(_ choice: ConflictFileChoice) async {
        guard let entry = selectedEntry, let repository = environment.repositoryProvider() else { return }
        await perform { await self.environment.service.resolveWholeFile(choice, file: entry.id, in: repository) }
    }

    public func finishOperation() async {
        guard let operation, let repository = environment.repositoryProvider() else { return }
        isWorking = true
        let outcome = await environment.service.finish(operation, in: repository)
        statusMessage = outcome
        await environment.onChanged(repositoryPath)
        entries = []
        selectedPath = nil
        await load()
        isWorking = false
    }

    private func perform(_ work: @escaping () async -> GitActionOutcome) async {
        guard let path = selectedPath else { return }
        isWorking = true
        let outcome = await work()
        statusMessage = outcome
        if case .succeeded = outcome, let index = entries.firstIndex(where: { $0.id == path }) {
            entries[index].isResolved = true
            await environment.onChanged(repositoryPath)
            if let next = entries.first(where: { !$0.isResolved }) {
                select(next.id)
            }
        }
        isWorking = false
    }
}
