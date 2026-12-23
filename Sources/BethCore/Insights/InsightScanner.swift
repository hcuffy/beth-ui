import Foundation

public struct InsightScanner: InsightScanning {
    private let fileSystem: any InsightFileSystem
    private let sources: [any InsightSource]
    private let clock: @Sendable () -> Date

    public init(
        homeDirectory: String = NSHomeDirectory(), fileSystem: any InsightFileSystem = RealInsightFileSystem(),
        runner: any CommandRunner = ProcessCommandRunner(timeout: 30), approvals: any RepositoryApprovals = UserDefaultsRepositoryApprovals()
    ) {
        let folders = InsightClaudeFolders(homeDirectory: homeDirectory)
        self.init(
            fileSystem: fileSystem,
            sources: [
                InsightSkillsSource(claudeFolders: { folders.paths() }),
                InsightSessionsSource(
                    locations: InsightSessionLocations(claudeFolders: { folders.paths() }, homeDirectory: homeDirectory),
                    t3Reader: InsightT3OutOfProcessReader.live()),
                InsightGitSource(runner: runner, approvals: approvals),
                InsightAppsSource(
                    folders: ["/Applications", homeDirectory + "/Applications"], runner: runner,
                    locateBrew: { await ExecutableSearchPath.shared.resolver().resolve("brew") }),
            ], clock: { Date() })
    }

    init(fileSystem: any InsightFileSystem, sources: [any InsightSource], clock: @escaping @Sendable () -> Date) {
        self.fileSystem = fileSystem
        self.sources = sources
        self.clock = clock
    }

    public func scan(request: InsightScanRequest) async -> InsightScanResult {
        let guarded = InsightGuardedFileSystem(base: fileSystem)
        let now = clock()
        let context = InsightScanContext(request: request, fileSystem: guarded, now: now)
        var input = InsightAnalysisInput(now: now, skills: nil, sessions: nil, trackedKeys: request.trackedSignalKeys)
        var extraInsights: [Insight] = []
        var extraOccurrences: [String: [Date]] = [:]
        var skippedRepositories = 0
        var unreadableSources: [String] = []
        var installedTools: InsightInstalledTools?
        for source in sources where source.isEnabled(in: request.sources) {
            guard !Task.isCancelled else { break }
            let output = await source.collect(context: context)
            if let skills = output.skills { input.skills = (input.skills ?? []) + skills }
            if let sessions = output.sessions { input.sessions = (input.sessions ?? []) + sessions }
            extraInsights.append(contentsOf: output.insights)
            extraOccurrences.merge(output.occurrences) { first, _ in first }
            skippedRepositories += output.skippedRepositoryCount
            unreadableSources += output.unreadableSources
            installedTools = output.installedTools ?? installedTools
        }
        let analysis = InsightAnalyzer.analyze(input)
        var insights = analysis.insights + extraInsights
        if let installedTools { insights = InsightToolCombiner.combine(insights, installed: installedTools, now: now) }
        var result = InsightScanResult(
            insights: insights, skippedProtectedCount: guarded.skippedProtectedCount,
            skippedRepositoryCount: skippedRepositories, occurrences: analysis.occurrences.merging(extraOccurrences) { _, extra in extra })
        result.unreadableSources = unreadableSources
        return result
    }
}
