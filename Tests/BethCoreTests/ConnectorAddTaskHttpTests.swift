import Darwin
import Foundation
import Testing

@testable import BethCore

@MainActor
private final class HeldNotifier: ConnectorApprovalNotifying {
    private(set) var prompts: [ConnectorApprovalPrompt] = []

    func post(_ prompt: ConnectorApprovalPrompt) async -> Bool {
        prompts.append(prompt)
        return true
    }

    func withdraw(id: String) {}
}

private struct HttpClient: Sendable {
    let port: Int

    func open(_ body: Data, sessionId: String?) -> Int32? {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = UInt16(port).bigEndian
        address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
        let connected = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard connected == 0 else {
            close(descriptor)
            return nil
        }
        var timeout = timeval(tv_sec: 60, tv_usec: 0)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        let session = sessionId.map { "Mcp-Session-Id: \($0)\r\n" } ?? ""
        let head =
            "POST /mcp HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer \(ConnectorFixtures.token)\r\n\(session)"
            + "Content-Type: application/json\r\nContent-Length: \(body.count)\r\n\r\n"
        HelperSocketIO.writeAll(descriptor: descriptor, data: Data(head.utf8) + body)
        return descriptor
    }

    func send(_ body: Data, sessionId: String?) async -> String {
        await BlockingWork.run {
            guard let descriptor = open(body, sessionId: sessionId) else { return "" }
            defer { close(descriptor) }
            return HelperSocketIO.readAll(descriptor: descriptor, limit: 1_000_000).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }
}

@MainActor
private struct ConnectorStack {
    let notifier = HeldNotifier()
    let store = LocalTasksStore()
    let gate: ConnectorApprovalGate
    let server: ConnectorSocketServer
    let client: HttpClient

    init(requestsPerSecond: Int) throws {
        let gate = ConnectorApprovalGate(notifier: notifier)
        let store = store
        let writes = ConnectorWriteActions(
            approve: { await gate.requestApproval(tool: $0.tool, summary: $0.summary) },
            addTask: { draft throws(LocalTaskError) in try store.add(draft) })
        let data = ConnectorDataSource(
            liveSessions: { [] }, today: { ConnectorTodayInput(now: Date(), meetings: nil, inboxItems: [], timer: nil) }, writes: writes)
        let gateway = ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { ConnectorFixtures.token }, config: { ConnectorFixtures.config(tools: ConnectorFixtures.allTools) },
                tools: ConnectorToolRunner(data: data), log: LogRecorder().sink,
                rateLimiter: ConnectorRateLimiter(perSecond: requestsPerSecond, perMinute: 60, now: { 0 })))
        server = ConnectorSocketServer(port: 0, admits: gateway.admitsHeaders) { await gateway.handle($0) }
        self.gate = gate
        client = HttpClient(port: try server.start().port)
    }

    func session() async throws -> String {
        let reply = await client.send(ConnectorFixtures.body("initialize"), sessionId: nil)
        let line = try #require(reply.components(separatedBy: "\r\n").first { $0.hasPrefix("Mcp-Session-Id: ") })
        return String(line.dropFirst("Mcp-Session-Id: ".count))
    }

    var addTask: Data {
        ConnectorFixtures.body(
            "tools/call", id: 2, params: ["name": .string("add_task"), "arguments": .object(["title": .string("Buy milk")])])
    }

    func pendingCall(sessionId: String) -> Task<String, Never> {
        let client = client
        let body = addTask
        return Task { await client.send(body, sessionId: sessionId) }
    }
}

@MainActor
struct ConnectorAddTaskHttpTests {
    @Test func aPendingApprovalAddsNothingUntilApprovedAndThenOnlyOnce() async throws {
        let stack = try ConnectorStack(requestsPerSecond: 10)
        defer { stack.server.stop() }
        let session = try await stack.session()
        let call = stack.pendingCall(sessionId: session)
        #expect(await eventually { stack.notifier.prompts.count == 1 })
        #expect(await stack.client.send(ConnectorFixtures.body("ping"), sessionId: session).hasPrefix("HTTP/1.1 200"))
        #expect(stack.store.tasks.isEmpty)
        let id = try #require(stack.notifier.prompts.first?.id)
        stack.gate.resolve(id: id, approved: true)
        stack.gate.resolve(id: id, approved: true)
        #expect(await call.value.contains("\"added\":true"))
        #expect(stack.store.tasks.map(\.title) == ["Buy milk"])
        #expect(stack.notifier.prompts.count == 1)
    }

    @Test func aRateLimitedRetryNeverReachesTheApprovalOrTheStore() async throws {
        let stack = try ConnectorStack(requestsPerSecond: 2)
        defer { stack.server.stop() }
        let session = try await stack.session()
        let call = stack.pendingCall(sessionId: session)
        #expect(await eventually { stack.notifier.prompts.count == 1 })
        let retry = await stack.client.send(stack.addTask, sessionId: session)
        #expect(retry.hasPrefix("HTTP/1.1 429"))
        #expect(retry.contains("Retry-After: "))
        #expect(stack.notifier.prompts.count == 1)
        stack.gate.resolve(id: try #require(stack.notifier.prompts.first?.id), approved: true)
        #expect(await call.value.contains("\"added\":true"))
        #expect(stack.store.tasks.count == 1)
    }

    @Test func aClientThatLeavesWhilePendingGetsAtMostOneTask() async throws {
        let stack = try ConnectorStack(requestsPerSecond: 10)
        defer { stack.server.stop() }
        let session = try await stack.session()
        let descriptor = try #require(stack.client.open(stack.addTask, sessionId: session))
        #expect(await eventually { stack.notifier.prompts.count == 1 })
        close(descriptor)
        #expect(stack.store.tasks.isEmpty)
        stack.gate.resolve(id: try #require(stack.notifier.prompts.first?.id), approved: true)
        #expect(await eventually { stack.store.tasks.count == 1 })
        #expect(await stack.client.send(ConnectorFixtures.body("ping"), sessionId: session).hasPrefix("HTTP/1.1 200"))
        #expect(stack.store.tasks.count == 1)
        #expect(stack.notifier.prompts.count == 1)
    }
}
