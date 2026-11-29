import Foundation
import Testing

@testable import BethCore

struct CustomAccountDraftTests {
    private func validService() -> CustomAccountDraft {
        var draft = CustomAccountDraft(kind: .service, id: UUID(uuidString: "11111111-2222-3333-4444-555555555555") ?? UUID())
        draft.name = "Example API"
        draft.baseUrl = "https://api.example.com"
        draft.token = "example-token"
        return draft
    }

    @Test func emptyDraftReportsIssues() {
        let draft = CustomAccountDraft(kind: .service)
        #expect(!draft.isValid)
        #expect(draft.issues[.name] != nil)
        #expect(draft.issues[.baseUrl] != nil)
        #expect(draft.issues[.token] != nil)
        #expect(draft.build() == nil)
    }

    @Test func serviceBuildsAccountAndKeepsTokenOutOfConfig() throws {
        let submission = try #require(validService().build())
        #expect(submission.secrets == ["custom.11111111-2222-3333-4444-555555555555.token": "example-token"])
        guard case .service(let config) = submission.account.kind else {
            Issue.record("expected service")
            return
        }
        #expect(config.tokenReference == "custom.11111111-2222-3333-4444-555555555555.token")
        #expect(config.authStyle == .bearer)
        let json = String(decoding: try JSONEncoder().encode(submission.account), as: UTF8.self)
        #expect(!json.contains("example-token"))
    }

    @Test func customHeaderNeedsValidName() {
        var draft = validService()
        draft.authChoice = .header
        draft.headerName = "Bad Name"
        #expect(draft.issues[.headerName] != nil)
        draft.headerName = "X-Api-Key"
        #expect(draft.isValid)
        #expect(CustomAuthStyle.header(name: "X-Api-Key").headerValue(token: "t") == "t")
        #expect(CustomAuthStyle.bearer.headerValue(token: "t") == "Bearer t")
    }

    @Test func editingKeepsExistingTokenWhenBlank() throws {
        let original = try #require(validService().build())
        var draft = CustomAccountDraft(account: original.account)
        #expect(draft.token.isEmpty)
        #expect(draft.isValid)
        draft.name = "Renamed"
        let updated = try #require(draft.build())
        #expect(updated.secrets.isEmpty)
        #expect(updated.account.kind == original.account.kind)
    }

    @Test func stdioSecretEnvironmentValuesMoveToSecrets() throws {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Local"
        draft.command = "npx"
        draft.argumentEntries = ["-y", "", "package"].map { CustomDraftEntry(value: $0) }
        var plain = CustomDraftEntry()
        plain.name = "REGION"
        plain.value = "eu"
        var secret = CustomDraftEntry()
        secret.name = "API_KEY"
        secret.value = "example-secret"
        secret.isSecret = true
        draft.environment = [plain, secret]
        let submission = try #require(draft.build())
        guard case .mcp(let config) = submission.account.kind, case .stdio(_, let arguments, let environment) = config.transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(arguments == [.plain("-y"), .plain("package")])
        #expect(environment[0].value == .plain(value: "eu"))
        let reference = "custom.\(draft.id.uuidString.lowercased()).env.API_KEY"
        #expect(environment[1].value == .secret(reference: reference))
        #expect(submission.secrets == [reference: "example-secret"])
        #expect(submission.account.secretReferences == [reference])
    }

    @Test func duplicateAndInvalidEntriesAreFlagged() {
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "Remote"
        draft.url = "https://mcp.example.com"
        var first = CustomDraftEntry()
        first.name = "X-Key"
        first.value = "a"
        var second = CustomDraftEntry()
        second.name = "x-key"
        second.value = "b"
        var third = CustomDraftEntry()
        third.name = "X-Secret"
        third.isSecret = true
        draft.headers = [first, second, third]
        #expect(draft.issues[.entry(second.id)] != nil)
        #expect(draft.issues[.entry(third.id)] != nil)
        #expect(draft.issues[.entry(first.id)] == nil)
    }

    @Test func httpRejectsPlainHttpRemoteUrl() {
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "Remote"
        draft.url = "http://mcp.example.com"
        #expect(draft.issues[.url] != nil)
        draft.url = "http://localhost:3000/mcp"
        #expect(draft.isValid)
    }

    @Test func kindLabels() throws {
        var http = CustomAccountDraft(kind: .mcpHttp)
        http.name = "A"
        http.url = "https://mcp.example.com"
        var stdio = CustomAccountDraft(kind: .mcpStdio)
        stdio.name = "B"
        stdio.command = "npx"
        #expect(try #require(http.build()).account.kindLabel == "MCP HTTP")
        #expect(try #require(stdio.build()).account.kindLabel == "MCP stdio")
        #expect(try #require(validService().build()).account.kindLabel == "Service")
    }
}
