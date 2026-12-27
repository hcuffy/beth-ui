import Foundation
import Testing

@testable import BethCore

struct ConnectorGatewayTests {
    private func makeGateway(
        recorder: LogRecorder, tools: FakeConnectorTools = FakeConnectorTools(), origins: Set<String> = [],
        limiter: ConnectorRateLimiter = ConnectorRateLimiter(now: { 0 })
    ) -> ConnectorGateway {
        ConnectorGateway(
            dependencies: ConnectorGatewayDependencies(
                token: { ConnectorFixtures.token }, config: { ConnectorFixtures.config(origins: origins) }, tools: tools,
                log: recorder.sink, rateLimiter: limiter, unauthenticatedRateLimiter: .unauthenticated(now: { 0 })))
    }

    private func request(
        method: String = "POST", path: String = "/mcp", token: String? = ConnectorFixtures.token, extra: [String: String] = [:],
        body: Data = ConnectorFixtures.body("initialize")
    ) -> ConnectorHttpRequest {
        var headers = extra
        if let token { headers["authorization"] = "Bearer \(token)" }
        return ConnectorHttpRequest(method: method, path: path, headers: headers, body: body)
    }

    @Test func missingAndWrongTokensGet401WithChallenge() async {
        let recorder = LogRecorder()
        let gateway = makeGateway(recorder: recorder)
        let missing = await gateway.handle(request(token: nil))
        let wrong = await gateway.handle(request(token: "wrong"))
        #expect(missing.status == 401)
        #expect(wrong.headers["WWW-Authenticate"] == "Bearer")
        #expect(recorder.recorded == ["-:rejected-auth", "-:rejected-auth"])
    }

    @Test func unauthenticatedRequestsLearnNothingAboutPaths() async {
        let gateway = makeGateway(recorder: LogRecorder())
        let response = await gateway.handle(request(path: "/other", token: nil))
        #expect(response.status == 401)
    }

    @Test func foreignOriginsGet403AndListedOnesPass() async {
        let recorder = LogRecorder()
        let gateway = makeGateway(recorder: recorder, origins: ["https://beth.example.com"])
        let foreign = await gateway.handle(request(extra: ["origin": "https://evil.example.com"]))
        #expect(foreign.status == 403)
        #expect(recorder.recorded == ["-:rejected-origin"])
        let listed = await gateway.handle(request(extra: ["origin": "https://beth.example.com"]))
        #expect(listed.status == 200)
        let noOriginList = makeGateway(recorder: recorder)
        #expect(await noOriginList.handle(request(extra: ["origin": "https://beth.example.com"])).status == 403)
    }

    @Test func clientsWithoutAnOriginNeedOnlyTheTokenEvenWithAnAllowlist() async {
        let gateway = makeGateway(recorder: LogRecorder(), origins: ["https://beth.example.com"])
        #expect(await gateway.handle(request()).status == 200)
        #expect(await gateway.handle(request(token: nil)).status == 401)
        #expect(await gateway.handle(request(extra: ["origin": ""])).status == 403)
    }

    @Test func routingMethodsPathsAndEmptyBodies() async {
        let gateway = makeGateway(recorder: LogRecorder())
        let get = await gateway.handle(request(method: "GET"))
        #expect(get.status == 405)
        #expect(get.headers["Allow"] == "POST")
        #expect(await gateway.handle(request(path: "/other")).status == 404)
        #expect(await gateway.handle(request(body: Data())).status == 400)
    }

    @Test func rateLimitedRequestsGet429AndAreLogged() async {
        let recorder = LogRecorder()
        let gateway = makeGateway(recorder: recorder)
        var last: ConnectorHttpResponse?
        for _ in 0..<12 { last = await gateway.handle(request()) }
        #expect(last?.status == 429)
        #expect(Int(last?.headers["Retry-After"] ?? "") ?? 0 >= 1)
        #expect(recorder.recorded.filter { $0 == "-:rate-limited" }.count == 2)
    }

    @Test func floodWithoutTheTokenCannotBlockTheRealClient() async {
        let recorder = LogRecorder()
        let gateway = makeGateway(recorder: recorder)
        var statuses: [Int] = []
        for _ in 0..<50 { statuses.append(await gateway.handle(request(token: "wrong")).status) }
        #expect(statuses.filter { $0 == 401 }.count == ConnectorLimits.unauthenticatedRequestsPerSecond)
        #expect(statuses.filter { $0 == 429 }.count == 50 - ConnectorLimits.unauthenticatedRequestsPerSecond)
        for _ in 0..<10 { #expect(await gateway.handle(request()).status == 200) }
        #expect(await gateway.handle(request()).status == 429)
    }

    @Test func toolCallsAreLoggedWithTheToolNameOnly() async throws {
        let recorder = LogRecorder()
        let tools = FakeConnectorTools()
        let gateway = makeGateway(recorder: recorder, tools: tools)
        let initialized = await gateway.handle(request())
        let session = try #require(initialized.headers["Mcp-Session-Id"])
        let call = ConnectorFixtures.body(
            "tools/call", params: ["name": .string("get_agent_status"), "arguments": .object(["secret": .string("value")])])
        let response = await gateway.handle(request(extra: ["mcp-session-id": session], body: call))
        #expect(response.status == 200)
        #expect(recorder.recorded == ["get_agent_status:allowed"])
    }
}
