import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct CustomAccountSecretStorageTests {
    private func makeDirectory() -> String {
        NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)/Beth"
    }

    private func mcpAccount(arguments: [CustomArgument] = [], environment: [CustomEntry] = []) -> CustomAccount {
        CustomAccount(
            id: UUID(), name: "Local",
            kind: .mcp(CustomMcpConfig(isEnabled: true, transport: .stdio(command: "node", arguments: arguments, environment: environment))))
    }

    @Test func saveRefusesPlainSecretValues() {
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: makeDirectory()))
        let environment = mcpAccount(environment: [CustomEntry(name: "API_TOKEN", value: .plain(value: "abc"))])
        let argument = mcpAccount(arguments: [.plain("--password"), .plain("example")])
        let url = CustomAccount(
            id: UUID(), name: "Remote",
            kind: .mcp(
                CustomMcpConfig(
                    isEnabled: true, transport: .http(url: "https://user:example-pass@mcp.example.com", headers: []))))
        let header = CustomAccount(
            id: UUID(), name: "Remote",
            kind: .mcp(
                CustomMcpConfig(
                    isEnabled: true,
                    transport: .http(url: "https://mcp.example.com", headers: [CustomEntry(name: "X-Api-Key", value: .plain(value: "abc"))]))))
        for account in [environment, argument, url, header] {
            #expect(throws: CustomAccountsError.self) { try storage.save([account]) }
        }
        #expect(!FileManager.default.fileExists(atPath: makeDirectory() + "/custom-accounts.json"))
    }

    @Test func saveAcceptsSecretReferencesAndEmptyValues() throws {
        let storage = CustomAccountsStorage(paths: BethSupportPaths(directory: makeDirectory()))
        let account = mcpAccount(
            arguments: [.plain("--api-key"), .secret(reference: "custom.x.arg.1")],
            environment: [
                CustomEntry(name: "API_TOKEN", value: .secret(reference: "custom.x.env.API_TOKEN")),
                CustomEntry(name: "MODE", value: .plain(value: "")),
            ])
        try storage.save([account])
        #expect(try storage.load() == [account])
    }

    @Test func storeRefusesPlainSecretBeforeWritingToTheKeychain() throws {
        let secrets = InMemorySecretStore()
        let store = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: makeDirectory())), secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
        let account = mcpAccount(environment: [CustomEntry(name: "SECRET", value: .plain(value: "abc"))])
        #expect(throws: CustomAccountsError.self) {
            try store.save(CustomAccountSubmission(account: account, secrets: ["custom.x": "abc"]))
        }
        #expect(secrets.accounts.isEmpty)
    }

    @Test func loadMigratesSecretLikePlainValuesAndRewritesTheFile() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let account = mcpAccount(
            arguments: [.plain("server.js"), .plain("--token=abc123")],
            environment: [
                CustomEntry(name: "COOKIE", value: .plain(value: "session=example")), CustomEntry(name: "MODE", value: .plain(value: "fast")),
            ])
        let document = CustomAccountsDocument(version: 1, accounts: [account])
        try JSONEncoder().encode(document).write(to: URL(fileURLWithPath: directory + "/custom-accounts.json"))
        let secrets = InMemorySecretStore()
        let store = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)), secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
        #expect(store.loadError == nil)
        let text = try String(contentsOfFile: directory + "/custom-accounts.json", encoding: .utf8)
        #expect(!text.contains("abc123"))
        #expect(!text.contains("session=example"))
        #expect(text.contains("fast"))
        let migrated = try #require(store.accounts.first)
        #expect(migrated.secretReferences.count == 2)
        for reference in migrated.secretReferences { #expect(try secrets.readSecret(account: reference) != nil) }
        #expect(Set(secrets.accounts) == Set(migrated.secretReferences))
    }

    @Test func legacyFileWithStringArgumentsStillDecodes() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: (directory as NSString).deletingLastPathComponent) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let json = """
            {"version":1,"accounts":[{"id":"\(id)","name":"Local","kind":{"mcp":{"_0":{"isEnabled":true,"transport":{"stdio":{"command":"node","arguments":["a.js"],"environment":[]}}}}}}]}
            """
        try json.write(toFile: directory + "/custom-accounts.json", atomically: true, encoding: .utf8)
        let accounts = try CustomAccountsStorage(paths: BethSupportPaths(directory: directory)).load()
        guard case .mcp(let config) = accounts[0].kind, case .stdio(_, let arguments, _) = config.transport else {
            Issue.record("expected stdio")
            return
        }
        #expect(arguments == [.plain("a.js")])
    }

    @Test func confirmationLineMasksSecretArguments() throws {
        let secrets = InMemorySecretStore()
        let store = CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: makeDirectory())), secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
        let account = mcpAccount(arguments: [.plain("server.js"), .secret(reference: "custom.x.arg.1")])
        let line = try #require(store.commandLineNeedingConfirmation(for: account))
        #expect(line.contains(McpSecretClassifier.maskedPreview))
        #expect(!line.contains("custom.x.arg.1"))
    }

    @Test func draftWarnsAndFixesSecretLookingFields() throws {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Local"
        draft.command = "node"
        draft.argumentEntries = ["server.js", "--api-key", "xyz"].map { CustomDraftEntry(value: $0) }
        var variable = CustomDraftEntry()
        variable.name = "SESSION_COOKIE"
        variable.value = "example"
        draft.environment = [variable]
        #expect(draft.secretWarnings.count == 2)
        #expect(!draft.isValid)
        draft.storeAllInKeychain()
        #expect(draft.secretWarnings.isEmpty)
        let submission = try #require(draft.build())
        #expect(submission.secrets.count == 2)
        #expect(CustomSecretPolicy.plainViolation(in: submission.account) == nil)
    }

    @Test func argumentSecretsKeepTheirReferenceWhenEditing() throws {
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Local"
        draft.command = "node"
        var entry = CustomDraftEntry(value: "example-value")
        entry.isSecret = true
        draft.argumentEntries = [entry]
        let first = try #require(draft.build())
        let reloaded = CustomAccountDraft(account: first.account)
        let second = try #require(reloaded.build())
        #expect(second.account.secretReferences == first.account.secretReferences)
        #expect(second.secrets.isEmpty)
    }
}
