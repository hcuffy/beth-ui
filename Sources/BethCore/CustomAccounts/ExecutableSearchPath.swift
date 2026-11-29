import Foundation

public struct ExecutableSearchPathConfiguration: Sendable {
    public static let loginShellTimeout: TimeInterval = 5
    public static let defaultHomebrewDirectories = ["/opt/homebrew/bin", "/usr/local/bin"]
    public static let defaultHomebrewOptionRoot = "/opt/homebrew/opt"
    public static let defaultFinalDirectories = ["/usr/bin", "/bin"]

    public var environmentPath: String
    public var shell: String?
    public var runner: any CommandRunner
    public var homebrewDirectories: [String]
    public var homebrewOptionRoot: String

    public init(
        environmentPath: String = ProcessInfo.processInfo.environment["PATH"] ?? "",
        shell: String? = ProcessInfo.processInfo.environment["SHELL"],
        runner: any CommandRunner = ProcessCommandRunner(timeout: ExecutableSearchPathConfiguration.loginShellTimeout)
    ) {
        self.environmentPath = environmentPath
        self.shell = shell
        self.runner = runner
        homebrewDirectories = Self.defaultHomebrewDirectories
        homebrewOptionRoot = Self.defaultHomebrewOptionRoot
    }
}

public actor ExecutableSearchPath {
    public static let shared = ExecutableSearchPath()

    private let configuration: ExecutableSearchPathConfiguration
    private var loading: Task<[String], Never>?

    public init(configuration: ExecutableSearchPathConfiguration = ExecutableSearchPathConfiguration()) {
        self.configuration = configuration
    }

    public func directories() async -> [String] {
        if let loading { return await loading.value }
        let configuration = configuration
        let task = Task { await Self.build(configuration) }
        loading = task
        return await task.value
    }

    public func resolver() async -> ExecutableResolver {
        ExecutableResolver(searchDirectories: await directories())
    }

    public func resolver(for command: String) async -> ExecutableResolver {
        command.contains("/") ? ExecutableResolver() : await resolver()
    }

    private static func build(_ configuration: ExecutableSearchPathConfiguration) async -> [String] {
        let fromEnvironment = split(configuration.environmentPath)
        let fromLoginShell = await loginShellDirectories(configuration)
        let combined =
            fromEnvironment + fromLoginShell + configuration.homebrewDirectories + optionDirectories(configuration.homebrewOptionRoot)
            + ExecutableSearchPathConfiguration.defaultFinalDirectories
        var seen = Set<String>()
        return combined.filter { seen.insert($0).inserted }
    }

    private static func loginShellDirectories(_ configuration: ExecutableSearchPathConfiguration) async -> [String] {
        guard let shell = configuration.shell, shell.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: shell) else { return [] }
        let request = CommandRequest(executable: shell, arguments: ["-l", "-c", "printf %s \"$PATH\""])
        guard let result = try? await configuration.runner.run(request), result.exitCode == 0 else { return [] }
        let lastLine = result.standardOutput.split(separator: "\n", omittingEmptySubsequences: true).last.map(String.init) ?? ""
        return split(lastLine)
    }

    private static func optionDirectories(_ root: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []
        return names.sorted { $0.localizedStandardCompare($1) == .orderedDescending }.map { (root as NSString).appendingPathComponent($0) + "/bin" }
    }

    private static func split(_ path: String) -> [String] {
        path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
    }
}
