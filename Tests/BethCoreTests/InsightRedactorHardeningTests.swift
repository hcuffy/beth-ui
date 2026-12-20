import Testing

@testable import BethCore

struct InsightRedactorHardeningTests {
    private let credential = TestSecrets.opaqueCredential
    private let token = TestSecrets.githubToken

    @Test func quotedAssignmentsAreHidden() {
        #expect(InsightRedactor.redact("DB_PASSWORD=\"\(credential)\"") == "DB_PASSWORD=[hidden]")
        #expect(InsightRedactor.redact("API_KEY='\(credential)'") == "API_KEY=[hidden]")
        #expect(InsightRedactor.redact("export API_KEY=\"\(credential)\"") == "export API_KEY=[hidden]")
        #expect(InsightRedactor.redact("run API_KEY=\"\(credential)\" make") == "run API_KEY=[hidden] make")
    }

    @Test func quotedAssignmentWithSpacesIsHiddenWhole() {
        let result = InsightRedactor.redact("DB_PASSWORD=\"two words \(credential)\" next")
        #expect(result == "DB_PASSWORD=[hidden] next")
    }

    @Test func unterminatedQuoteStillHidesTheValue() {
        let result = InsightRedactor.redact("API_KEY=\"\(credential)")
        #expect(!result.contains(credential))
    }

    @Test func colonGluedSecretsAreHidden() {
        #expect(InsightRedactor.redact("GITHUB_TOKEN:\(token)") == "GITHUB_TOKEN:[hidden]")
        #expect(InsightRedactor.redact("token:\(token)") == "token:[hidden]")
        #expect(InsightRedactor.redact("Bearer:\(token)") == "Bearer:[hidden]")
        #expect(InsightRedactor.redact("API_KEY:\(credential)") == "API_KEY:[hidden]")
    }

    @Test func colonInOrdinaryTextIsKept() {
        #expect(InsightRedactor.redact("error: build failed at 10:30") == "error: build failed at 10:30")
        #expect(InsightRedactor.redact("see https://example.com/docs") == "see https://example.com/docs")
        #expect(InsightRedactor.redact("mode:fast") == "mode:fast")
    }

    @Test func basicCredentialsWithoutDigitsAreHidden() {
        #expect(TestSecrets.basicPayload.allSatisfy { !$0.isNumber })
        #expect(InsightRedactor.redact("Authorization: Basic \(TestSecrets.basicPayload)") == "Authorization: Basic [hidden]")
        #expect(InsightRedactor.redact("basic YWJjOmRlZg") == "basic [hidden]")
    }

    @Test func longBearerValuesWithoutDigitsAreHidden() {
        let letters = "abcdefghijklmnopqrstuvwxyz"
        #expect(InsightRedactor.redact("Bearer \(letters)") == "Bearer [hidden]")
        #expect(InsightRedactor.redact("Token \(letters)") == "Token [hidden]")
    }

    @Test func plainWordsAfterSchemesAreKept() {
        #expect(InsightRedactor.redact("basic settings page") == "basic settings page")
        #expect(InsightRedactor.redact("basic configuration") == "basic configuration")
        #expect(InsightRedactor.redact("the token validation step") == "the token validation step")
    }

    @Test func errorLinesKeepNoQuotedOrColonSecrets() {
        let quoted = InsightErrorLine.first(in: "failed with API_KEY=\"\(credential)\" code 7")
        #expect(quoted == "failed with API_KEY=[hidden] code N")
        let colon = InsightErrorLine.first(in: "bad TOKEN:\(token) twice")
        #expect(colon == "bad TOKEN:[hidden] twice")
    }
}
