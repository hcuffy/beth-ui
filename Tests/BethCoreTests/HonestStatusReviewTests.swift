import Foundation
import Synchronization
import Testing

@testable import BethCore

private actor Gate {
    private var waiter: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }
}

private final class UnreachableTaskClient: TaskClient, Sendable {
    let source = TaskSource.github
    let secondCall = Gate()
    private let calls = Mutex(0)

    var callCount: Int { calls.withLock { $0 } }

    func currentAccount() async throws(TaskClientError) -> TaskAccount { throw .missingToken }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        if call > 1 { await secondCall.wait() }
        throw .transport(message: "Offline.")
    }
}

@MainActor
private final class TasksResponder: HelperResponder {
    let store: TasksStore

    init(store: TasksStore) {
        self.store = store
    }

    func respond(to command: HelperCommand) async -> HelperResponse {
        await store.commandLineResponse()
    }
}

@MainActor
struct HonestCommandLineTests {
    @Test func tasksWaitsForARunningRefreshAndReportsTheFailure() async throws {
        let client = UnreachableTaskClient()
        let store = TasksStore(dependencies: TasksStoreDependencies(makeClient: { $0 == .github ? client : nil }))
        await store.refresh()
        let running = Task { await store.refresh() }
        while client.callCount < 2 { await Task.yield() }
        #expect(store.isRefreshing)
        let request = try HelperCodec.encode(HelperRequest(command: "tasks"))
        let answer = Task { await HelperDispatcher.handle(request, responder: TasksResponder(store: store)) }
        for _ in 0..<20 { await Task.yield() }
        await client.secondCall.open()
        await running.value
        let response = try #require(HelperCodec.decodeResponse(await answer.value))
        #expect(!response.ok)
        #expect(response.error == "GitHub: Offline.")
    }

    @Test func partialFailureKeepsTasksApartFromTheError() {
        let item = WorkItem(
            source: .github, kind: .issue, identifier: "example/app#1", title: "Fix login",
            url: URL(filePath: "/x"))
        let status = TaskListStatus(
            sourceStates: [.github: .loaded(count: 1), .gitlab: .failed(message: "Offline.")], hasRefreshed: true, health: .running)
        let response = HelperFormatter.taskResponse([item], status: status)
        #expect(!response.ok)
        #expect(response.lines?.count == 1)
        #expect(response.error == "GitLab: Offline.")
    }
}

@MainActor
struct HonestSettingsTests {
    @Test func storedBadAddressIsNotCalledUnsaved() {
        let message = AppSettings.storedBaseUrlProblem("http://github.example.com")
        #expect(message?.contains("saved address is not secure") == true)
        #expect(message?.contains("Not saved") == false)
    }

    @Test(arguments: ["", "not a url", "https://"])
    func invalidStoredAddressIsCalledNotValid(address: String) {
        let message = AppSettings.storedBaseUrlProblem(address)
        #expect(message?.contains("is not valid, so") == true)
        #expect(message?.contains("not secure") == false)
    }

    @Test func aSavedHttpsAddressWithCredentialsSaysWhy() {
        let message = AppSettings.storedBaseUrlProblem("https://user:test-token@example.com")
        #expect(message?.contains("must not contain a user name or password") == true)
        #expect(message?.contains("must start with") == false)
    }

    @Test func returningToTheStoredAddressClearsTheRejection() throws {
        let suiteName = "io.github.hcuffy.beth.tests.honest-\(UUID().uuidString)"
        let settings = AppSettings(userDefaults: try #require(UserDefaults(suiteName: suiteName)))
        let rejected = settings.commitBaseUrl("http://github.example.com", for: .github)
        #expect(rejected.problem?.hasPrefix("Not saved.") == true && !rejected.needsRefresh)
        let restored = settings.commitBaseUrl(AppSettings.defaultGithubBaseUrl, for: .github)
        #expect(restored == BaseUrlCommit(problem: nil, needsRefresh: false))
    }

    @Test func savingACorrectedAddressRefreshesTasksAndClearsTheFault() async throws {
        let suiteName = "io.github.hcuffy.beth.tests.honest-\(UUID().uuidString)"
        let settings = AppSettings(userDefaults: try #require(UserDefaults(suiteName: suiteName)))
        settings.githubBaseUrl = "http://github.example.com"
        let secrets = InMemorySecretStore()
        try secrets.saveToken("test-token", for: .github)
        let transport = RecordingTaskTransport { request in
            jsonResponse(request.url?.path().contains("search") == true ? #"{"total_count":0,"items":[]}"# : "[]")
        }
        let factory = TaskClientFactory(secrets: secrets, settings: settings, transport: transport)
        let tasks = TasksStore(dependencies: factory.dependencies)
        let refresher = TokenRefresher(
            targets: TokenRefreshTargets(
                tasks: tasks, slack: SlackStore(dependencies: SlackStoreDependencies(makeClient: { nil })),
                focus: FocusStore(settings: settings, dependencies: FocusStoreDependencies(makeClient: { nil })),
                vacation: VacationStore(settings: settings, dependencies: VacationStoreDependencies(makeClient: { nil }))))
        await tasks.refresh()
        #expect(tasks.supervisor.health(of: .tasks).isFaulted)
        let commit = settings.commitBaseUrl("https://github.example.com", for: .github)
        #expect(commit == BaseUrlCommit(problem: nil, needsRefresh: true))
        await refresher.tokenChanged(for: .github)
        #expect(!tasks.supervisor.health(of: .tasks).isFaulted)
        #expect(!transport.recorded.isEmpty)
    }

    @Test func offFeaturesStayOffWithSlackConnected() {
        var services = ConnectedServices.none
        services.hasSlack = true
        services.hasMcpServers = true
        var facts = FeatureSetupFacts(services: services)
        for feature in [FeatureId.calendar, .focus, .vacation, .mcpWidgets] {
            #expect(facts.statusText(of: feature, health: .running) == "Off")
        }
        facts.services.hasCalendar = true
        facts.isFocusActive = true
        facts.isVacationActive = true
        facts.hasPinnedWidgets = true
        for feature in [FeatureId.calendar, .focus, .vacation, .mcpWidgets] {
            #expect(facts.statusText(of: feature, health: .running) == "Running")
        }
    }

    @Test func pinRefusesACorruptWidgetsFileAndKeepsIt() throws {
        let fixture = McpWidgetsFixture()
        try FileManager.default.createDirectory(atPath: fixture.directory, withIntermediateDirectories: true)
        let path = fixture.directory + "/mcp-widgets.json"
        try "not json".write(toFile: path, atomically: true, encoding: .utf8)
        let storage = McpWidgetsStorage(paths: BethSupportPaths(directory: fixture.directory))
        let widgets = McpWidgetsStore(servers: fixture.servers, dependencies: McpWidgetsDependencies(storage: storage))
        let widget = McpWidget(
            serverId: UUID(), toolName: "echo", arguments: [:], title: "Example",
            settings: McpWidgetSettings(refreshMinutes: 5, notifiesOnChange: false, placements: [.inbox]))
        let tool = McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true))
        let message = McpWidgetsStorageError.unreadableFile.message
        #expect(throws: McpWidgetError.storageUnavailable(message)) { try widgets.pin(widget, tool: tool) }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "not json")
    }
}
