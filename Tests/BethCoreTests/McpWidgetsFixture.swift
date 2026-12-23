import Foundation
import Synchronization
import Testing

@testable import BethCore

final class LockedBox<Value: Sendable>: Sendable {
    private let storage: Mutex<Value>

    init(_ value: Value) {
        storage = Mutex(value)
    }

    func withLock<Result: Sendable>(_ body: (inout sending Value) -> sending Result) -> sending Result {
        storage.withLock(body)
    }
}

struct McpWidgetsSupervision {
    var supervisor: FeatureSupervisor?
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

@MainActor
final class McpWidgetsFixture {
    let directory = NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
    let accounts: CustomAccountsStore
    let servers: McpServersStore
    let widgets: McpWidgetsStore
    let client: FakeMcpToolClient
    private let clock = LockedBox(Date(timeIntervalSince1970: 1_000_000))
    private let notified = LockedBox<[UUID]>([])
    private let createdClients = LockedBox(0)

    init(
        tools: [McpToolDescriptor] = [McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true))],
        callDelay: Duration = .zero, failure: McpTestError? = nil, supervision: McpWidgetsSupervision = McpWidgetsSupervision()
    ) {
        client = FakeMcpToolClient(tools: tools, failure: failure, callDelay: callDelay)
        let secrets = InMemorySecretStore()
        let tester = CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        let paths = BethSupportPaths(directory: directory)
        accounts = CustomAccountsStore(storage: CustomAccountsStorage(paths: paths), secretStore: secrets, tester: tester).loaded()
        let shared = client
        let counter = createdClients
        var serversDependencies = McpServersDependencies(
            makeClient: { _ in
                counter.withLock { $0 += 1 }
                return shared
            },
            resolveEndpoint: { tester.mcpRequest(for: $0, pending: [:]) })
        serversDependencies.supervisor = supervision.supervisor
        servers = McpServersStore(accounts: accounts, dependencies: serversDependencies)
        let clockBox = clock
        let notifiedBox = notified
        var widgetsDependencies = McpWidgetsDependencies(
            storage: McpWidgetsStorage(paths: paths), now: { clockBox.withLock { $0 } },
            notifyChange: { widget in notifiedBox.withLock { $0.append(widget.id) } })
        widgetsDependencies.supervisor = supervision.supervisor
        widgetsDependencies.sleep = supervision.sleep
        widgets = McpWidgetsStore(servers: servers, dependencies: widgetsDependencies).loaded()
    }

    deinit {
        try? FileManager.default.removeItem(atPath: directory)
    }

    var notifiedIds: [UUID] { notified.withLock { $0 } }
    var clientCount: Int { createdClients.withLock { $0 } }

    func advance(minutes: Int) {
        clock.withLock { $0 = $0.addingTimeInterval(TimeInterval(minutes * 60)) }
    }

    func addHttp(name: String = "remote") throws -> UUID {
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = name
        draft.url = "https://mcp.example.com"
        try accounts.save(try #require(draft.build()))
        return draft.id
    }

    func addStdio() throws -> UUID {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "local"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/server.js")]
        try accounts.save(try #require(draft.build()))
        return draft.id
    }

    @discardableResult
    func pin(serverId: UUID, notifies: Bool = false, placements: Set<McpWidgetPlacement> = [.inbox]) throws -> McpWidget {
        let widget = McpWidget(
            serverId: serverId, toolName: "echo", arguments: [:], title: "Echo",
            settings: McpWidgetSettings(refreshMinutes: 5, notifiesOnChange: notifies, placements: placements))
        try widgets.pin(widget, tool: McpToolDescriptor(name: "echo", annotations: McpToolAnnotations(readOnlyHint: true)))
        return widget
    }
}
