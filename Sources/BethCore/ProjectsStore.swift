import Foundation
import Observation

@MainActor
@Observable
public final class ProjectsStore {
    public static let refreshThrottle: TimeInterval = 30
    public static let defaultFolderDebounce: Duration = .milliseconds(600)
    static let changeWorkerLimit = 4

    public private(set) var repositories: [GitRepository] = []
    public private(set) var isScanning = false
    public private(set) var lastScan: Date?
    public private(set) var folderPath: String
    public private(set) var folderMessage: String?
    public private(set) var scanDepth: Int
    public var searchText = ""
    public var folderInput: String {
        didSet { scheduleFolderApply() }
    }

    @ObservationIgnored public var folderDebounce = ProjectsStore.defaultFolderDebounce
    @ObservationIgnored public var onFolderApplied: (@MainActor @Sendable (String) -> Void)?
    @ObservationIgnored private let scanner: ProjectScanner
    @ObservationIgnored private let preferences: ProjectPreferences?
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var watcher: FileSystemWatcher?
    @ObservationIgnored private var tracker = RefreshTracker()
    @ObservationIgnored private var gitDirectories: [String: String] = [:]
    @ObservationIgnored private var folderGeneration = 0
    @ObservationIgnored private var scanSequence = 0
    @ObservationIgnored private var scanTask: Task<ProjectScanResult, Never>?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private(set) var changedPaths: Set<String> = []
    @ObservationIgnored private(set) var changeWorkerCount = 0

    public init(
        scanner: ProjectScanner, folderPath: String, preferences: ProjectPreferences? = nil, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.scanner = scanner
        self.preferences = preferences
        self.scanDepth = preferences?.scanDepth ?? ProjectPreferences.defaultScanDepth
        self.folderPath = folderPath
        self.folderInput = folderPath
        self.now = now
    }

    public var filteredRepositories: [GitRepository] {
        Self.filter(repositories, matching: searchText)
    }

    public var parentLabels: [String: String] {
        ProjectNameLabels.parentLabels(for: repositories)
    }

    public var canScanDeeper: Bool {
        scanDepth < ProjectPreferences.scanDepthRange.upperBound
    }

    public var folderExists: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: folderPath, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    public nonisolated static func filter(_ repositories: [GitRepository], matching text: String) -> [GitRepository] {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else {
            return repositories
        }
        return repositories.filter { repository in
            repository.name.localizedCaseInsensitiveContains(query) || repository.currentBranch.localizedCaseInsensitiveContains(query)
        }
    }

    public func refresh() async {
        guard isFolderAllowed else { return }
        scanTask?.cancel()
        scanSequence += 1
        let sequence = scanSequence
        let generation = folderGeneration
        let token = tracker.nextToken()
        let folder = folderPath
        let options = ProjectScanOptions(depth: scanDepth)
        isScanning = true
        let task = Task { [scanner] in await scanner.scan(folderPath: folder, options: options) }
        scanTask = task
        let result = await task.value
        guard sequence == scanSequence, generation == folderGeneration else { return }
        repositories = tracker.apply(scanned: result.repositories, token: token, to: repositories)
        gitDirectories = result.gitDirectories
        watcher?.update(gitDirectories: result.gitDirectories)
        lastScan = now()
        isScanning = false
    }

    public func setScanDepth(_ depth: Int) async {
        let clamped = ProjectPreferences.clamped(depth)
        guard clamped != scanDepth else { return }
        scanDepth = clamped
        preferences?.scanDepth = clamped
        await refresh()
    }

    public func scanDeeper() async {
        await setScanDepth(scanDepth + 1)
    }

    public func refreshIfStale() async {
        guard !isScanning else { return }
        if let lastScan, now().timeIntervalSince(lastScan) < Self.refreshThrottle {
            return
        }
        await refresh()
    }

    public func submitFolder() async {
        debounceTask?.cancel()
        await applyFolder(folderInput, requiresExistingFolder: false)
    }

    public func setFolder(path: String) async {
        folderInput = path
        await submitFolder()
    }

    public func approvalRisk(path: String) async -> RepositoryRisk? {
        await scanner.risk(path: path)
    }

    public func approve(path: String, fingerprint: String) async -> Bool {
        let approved = await scanner.approve(path: path, fingerprint: fingerprint)
        await refreshRepository(at: path)
        return approved
    }

    public func revokeApproval(path: String) async {
        scanner.revoke(path: path)
        await refreshRepository(at: path)
    }

    public func refreshRepository(at path: String) async {
        guard isInsideFolder(path), tracker.begin(path: path) else { return }
        let generation = folderGeneration
        repeat {
            let token = tracker.nextToken()
            let updated = await scanner.scanRepository(at: path)
            guard generation == folderGeneration else { return }
            repositories = tracker.apply(updated, token: token, to: repositories)
        } while tracker.finishPass(path: path)
    }

    public func startWatching() {
        stopWatching()
        guard isFolderAllowed else { return }
        let newWatcher = FileSystemWatcher(path: folderPath) { [weak self] paths in
            Task { @MainActor in
                self?.handleChanges(paths)
            }
        }
        newWatcher.update(gitDirectories: gitDirectories)
        newWatcher.start()
        watcher = newWatcher
    }

    public func stopWatching() {
        watcher?.stop()
        watcher = nil
        changedPaths = []
    }

    private func isInsideFolder(_ path: String) -> Bool {
        let standardized: (String) -> String = { URL(fileURLWithPath: $0).standardizedFileURL.path }
        return [standardized, GitChangeMatcher.normalized].contains { form in
            let folder = form(folderPath)
            let candidate = form(path)
            return candidate == folder || candidate.hasPrefix(folder + "/")
        }
    }

    private var isFolderAllowed: Bool {
        do {
            _ = try ProjectFolderPolicy.validated(folderPath)
            return true
        } catch {
            folderMessage = ProjectFolderPolicy.message(for: error)
            return false
        }
    }

    private func scheduleFolderApply() {
        debounceTask?.cancel()
        let delay = folderDebounce
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            await applyFolder(folderInput, requiresExistingFolder: true)
        }
    }

    private func applyFolder(_ rawPath: String, requiresExistingFolder: Bool) async {
        let validated: String
        do {
            validated = try ProjectFolderPolicy.validated(rawPath)
        } catch {
            folderMessage = ProjectFolderPolicy.message(for: error)
            return
        }
        if requiresExistingFolder {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: validated, isDirectory: &isDirectory), isDirectory.boolValue else { return }
        }
        folderMessage = nil
        guard validated != folderPath else { return }
        scanTask?.cancel()
        folderPath = validated
        folderGeneration += 1
        tracker.reset()
        gitDirectories = [:]
        repositories = []
        onFolderApplied?(validated)
        startWatching()
        await refresh()
    }

    func handleChanges(_ paths: Set<String>) {
        changedPaths.formUnion(paths)
        for _ in 0..<min(Self.changeWorkerLimit - changeWorkerCount, changedPaths.count) {
            changeWorkerCount += 1
            Task {
                while let path = changedPaths.popFirst() { await refreshRepository(at: path) }
                changeWorkerCount -= 1
            }
        }
    }
}
