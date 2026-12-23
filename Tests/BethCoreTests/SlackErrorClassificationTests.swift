import Testing

@testable import BethCore

struct SlackErrorClassificationTests {
    @Test(arguments: [SlackError.unauthorized, .missingToken, .missingScope(needed: "im:read")])
    func credentialProblemsArePermanent(error: SlackError) {
        #expect(error.failureKind == .permanent)
    }

    @Test func rateLimitKeepsTheServerDelay() {
        #expect(SlackError.rateLimited(retryAfterSeconds: 42).failureKind == .rateLimited(seconds: 42))
        #expect(SlackError.rateLimited(retryAfterSeconds: nil).failureKind == .rateLimited(seconds: nil))
    }

    @Test(arguments: [
        SlackError.http(status: 500), .http(status: 403), .transport(message: "offline"), .decoding(message: "bad"), .remote(code: "fatal_error"),
    ])
    func everythingElseIsTransient(error: SlackError) {
        #expect(error.failureKind == .transient)
    }

    @Test func theMessageIsTheClassifiedMessage() {
        let error: any ClassifiedError = SlackError.unauthorized
        #expect(error.message == "Slack rejected the token.")
    }
}
