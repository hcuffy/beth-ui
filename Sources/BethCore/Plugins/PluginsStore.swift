import Foundation
import Observation

public struct ClaudeLocation: Sendable, Equatable {
    public let executable: String
    public let searchPath: String

    public init(executable: String, searchPath: String) {
        self.executable = executable
        self.searchPath = searchPath
    }

    public static func locate() async -> ClaudeLocation? {
        let resolver = await ExecutableSearchPath.shared.resolver()
        guard let executable = resolver.resolve(PluginCommandPlan.commandName) else { return nil }
        return ClaudeLocation(executable: executable, searchPath: resolver.pathValue)
    }
}

public struct PluginsDependencies: Sendable {
    public var runner: any CommandRunner
    public var discovery: SessionDiscovery
    public var locateClaude: @Sendable () async -> ClaudeLocation?

    public init(
        runner: any CommandRunner = ProcessCommandRunner(timeout: PluginCommandPlan.timeout), discovery: SessionDiscovery = SessionDiscovery(),
        locateClaude: @escaping @Sendable () async -> ClaudeLocation? = { await ClaudeLocation.locate() }
    ) {
        self.runner = runner
        self.discovery = discovery
        self.locateClaude = locateClaude
    }
}

public struct PluginActionResult: Sendable, Equatable {
    public let plan: PluginCommandPlan
    public let output: String
    public let isSuccess: Bool
}

@MainActor
@Observable
public final class PluginsStore {
    public private(set) var folders: [PluginFolderIndex] = []
    public private(set) var isScanning = false
    public private(set) var hasLoaded = false
    public private(set) var isRunning = false
    public private(set) var lastResult: PluginActionResult?
    public var selectedConfigPath: String?

    @ObservationIgnored private let dependencies: PluginsDependencies
    @ObservationIgnored private var watcher: PathChangeWatcher?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?

    public init(dependencies: PluginsDependencies = PluginsDependencies()) {
        self.dependencies = dependencies
    }

    public var configs: [ConfigDirectory] { folders.map(\.config) }

    public var selectedFolder: PluginFolderIndex? {
        folders.first { $0.config.path == selectedConfigPath } ?? folders.first
    }

    public var runnables: [PluginRunnable] { folders.flatMap(\.runnables) }

    public func refresh() async {
        guard !isScanning else { return }
        isScanning = true
        let discovery = dependencies.discovery
        let scanned = await Task.detached { PluginIndex.scan(discovery.configDirectories()) }.value
        folders = scanned
        if !scanned.contains(where: { $0.config.path == selectedConfigPath }) { selectedConfigPath = scanned.first?.config.path }
        hasLoaded = true
        isScanning = false
        watcher?.update(paths: watchedPaths())
    }

    public func startWatching() {
        guard watcher == nil else { return }
        watcher = PathChangeWatcher { [weak self] in
            Task { @MainActor in self?.requestRefresh() }
        }
        watcher?.update(paths: watchedPaths())
    }

    public func stopWatching() {
        watcher?.stop()
        watcher = nil
        pendingRefresh?.cancel()
        pendingRefresh = nil
    }

    public func details(pluginId: String, config: ConfigDirectory) async {
        await run(action: .details, pluginId: pluginId, config: config)
    }

    public func perform(_ plan: PluginCommandPlan) async {
        await execute(plan)
        if !plan.action.isReadOnly { await refresh() }
    }

    public func clearResult() {
        lastResult = nil
    }

    private func run(action: PluginAction, pluginId: String, config: ConfigDirectory) async {
        do {
            await execute(try PluginCommandPlan(action: action, pluginId: pluginId, config: config))
        } catch {
            lastResult = nil
        }
    }

    private func execute(_ plan: PluginCommandPlan) async {
        isRunning = true
        defer { isRunning = false }
        guard let location = await dependencies.locateClaude() else {
            lastResult = PluginActionResult(plan: plan, output: PluginPlanError.claudeNotFound.message, isSuccess: false)
            return
        }
        do {
            let result = try await dependencies.runner.run(plan.request(executable: location.executable, searchPath: location.searchPath))
            lastResult = PluginActionResult(plan: plan, output: PluginCommandPlan.cappedOutput(result), isSuccess: result.exitCode == 0)
        } catch CommandRunnerError.timedOut {
            lastResult = PluginActionResult(plan: plan, output: "The command did not finish within 120 seconds.", isSuccess: false)
        } catch {
            lastResult = PluginActionResult(plan: plan, output: "The command could not run.", isSuccess: false)
        }
    }

    private func requestRefresh() {
        guard pendingRefresh == nil else { return }
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.pendingRefresh = nil
            await self?.refresh()
        }
    }

    private func watchedPaths() -> [String] {
        folders.flatMap { [$0.config.path + "/plugins", $0.config.path + "/skills"] }.filter { PluginFileReader.isDirectory($0) }
    }
}
