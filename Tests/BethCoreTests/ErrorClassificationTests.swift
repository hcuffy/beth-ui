import Testing

@testable import BethCore

struct ErrorClassificationTests {
    @Test(arguments: [HelperSocketError.pathTooLong, .notASocket, .alreadyRunning, .system("denied")])
    func everyHelperSocketFailureIsPermanentWithAMessage(error: HelperSocketError) {
        #expect(error.failureKind == .permanent)
        #expect(!error.message.isEmpty)
    }

    @Test func helperSocketMessagesNameTheCause() {
        #expect(HelperSocketError.system("denied").message == "The helper socket could not start: denied")
        #expect(HelperSocketError.alreadyRunning.message == "Another copy of Beth already answers on the helper socket.")
    }

    @Test(arguments: [ConnectorStartError.tokenNotSaved, .portInUse(8765), .serverFailed("denied")])
    func everyConnectorStartFailureIsPermanent(error: ConnectorStartError) {
        #expect(error.failureKind == .permanent)
    }

    @Test func connectorServerErrorsKeepThePortAndTheReason() {
        #expect(ConnectorStartError(.portInUse, port: 8765) == .portInUse(8765))
        #expect(ConnectorStartError(.system("denied"), port: 8765) == .serverFailed("denied"))
        #expect(ConnectorStartError.portInUse(8765).message == "Port 8765 is already in use.")
        #expect(ConnectorStartError.tokenNotSaved.message == "The access token could not be saved to the Keychain.")
    }

    @Test(arguments: [TaskClientError.missingToken, .invalidBaseUrl, .unauthorized, .forbidden])
    func taskCredentialAndConfigurationProblemsArePermanent(error: TaskClientError) {
        #expect(error.failureKind == .permanent)
    }

    @Test func aTaskRateLimitKeepsTheServerOutOfTheBreaker() {
        #expect(TaskClientError.rateLimited.failureKind == .rateLimited(seconds: nil))
    }

    @Test(arguments: [
        TaskClientError.http(status: 500), .transport(message: "offline"), .decoding(message: "bad"), .remote(message: "boom"),
    ])
    func otherTaskFailuresAreTransient(error: TaskClientError) {
        #expect(error.failureKind == .transient)
    }

    @Test(arguments: [
        McpTestError.launchFailed("missing"), .needsLogin(McpAuthChallenge()), .responseTooLarge, .http(status: 401),
        .http(status: 403),
    ])
    func mcpProblemsThatRetryingCannotFixArePermanent(error: McpTestError) {
        #expect(error.failureKind == .permanent)
    }

    @Test func anMcpRateLimitIsNotCountedAgainstTheServer() {
        #expect(McpTestError.http(status: 429).failureKind == .rateLimited(seconds: nil))
    }

    @Test(arguments: [
        McpTestError.closed, .timedOut(seconds: 30), .invalidResponse("x"), .rpc(code: -1, message: "x"), .http(status: 502),
        .transport("reset"), .toolFailed("x"),
    ])
    func otherMcpFailuresAreTransient(error: McpTestError) {
        #expect(error.failureKind == .transient)
    }

    @Test func anUnreadableTMetricAnswerIsPermanent() {
        #expect(TMetricError.unreadableOutput.failureKind == .permanent)
    }

    @Test func anMcpServerFailureKeepsTheCauseKindAndNamesTheServer() {
        let permanent = McpServerFailure(serverName: "example", cause: McpTestError.launchFailed("no such file"))
        #expect(permanent.failureKind == .permanent)
        #expect(permanent.message == "example: Could not start the server: no such file")
        let unknown = McpServerFailure(serverName: "example", cause: CancellationError())
        #expect(unknown.failureKind == .transient)
    }
}
