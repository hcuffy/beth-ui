import Foundation
import Testing

@testable import BethCore

@Suite(.usesPipes)
@MainActor
struct CustomAccountsStoreTests {
    private func makeDirectory() -> String {
        NSTemporaryDirectory() + "beth-tests-\(UUID().uuidString)"
    }

    private func makeStore(directory: String, secrets: InMemorySecretStore) -> CustomAccountsStore {
        CustomAccountsStore(
            storage: CustomAccountsStorage(paths: BethSupportPaths(directory: directory)),
            secretStore: secrets,
            tester: CustomAccountTester(secretStore: secrets, mcp: McpConnectionTester())
        ).loaded()
    }

    private func serviceSubmission(name: String = "Example") throws -> CustomAccountSubmission {
        var draft = CustomAccountDraft(kind: .service)
        draft.name = name
        draft.baseUrl = "https://api.example.com"
        draft.token = "example-token"
        return try #require(draft.build())
    }

    private func mcpSubmission() throws -> CustomAccountSubmission {
        var draft = CustomAccountDraft(kind: .mcpHttp)
        draft.name = "Remote"
        draft.url = "https://mcp.example.com"
        var header = CustomDraftEntry()
        header.name = "X-Key"
        header.value = "example-header-secret"
        header.isSecret = true
        draft.headers = [header]
        return try #require(draft.build())
    }

    @Test func savedAccountsPersistAndSecretsStayInTheSecretStore() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: directory, secrets: secrets)
        let service = try serviceSubmission()
        try store.save(service)
        try store.save(try mcpSubmission())
        #expect(store.accounts.count == 2)
        #expect(store.services.count == 1)
        #expect(store.mcpServers.count == 1)
        #expect(try secrets.readSecret(account: CustomAccountKeys.token(for: service.account.id)) == "example-token")
        let file = try String(contentsOfFile: directory + "/custom-accounts.json", encoding: .utf8)
        #expect(!file.contains("example-token"))
        #expect(!file.contains("example-header-secret"))
        let reloaded = makeStore(directory: directory, secrets: secrets)
        #expect(reloaded.accounts == store.accounts)
    }

    @Test func removeAlsoDeletesTheOAuthRecord() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: directory, secrets: secrets)
        let mcp = try mcpSubmission()
        try store.save(mcp)
        let oauth = McpOAuthRecordStore(secretStore: secrets)
        try oauth.save(McpAuthFixtures.record(expiresAt: nil), for: mcp.account.id)
        try store.remove(id: mcp.account.id)
        #expect(!oauth.hasRecord(for: mcp.account.id))
        #expect(secrets.accounts.isEmpty)
    }

    @Test func removeDeletesKeychainItemsAndAccount() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: directory, secrets: secrets)
        let mcp = try mcpSubmission()
        try store.save(try serviceSubmission())
        try store.save(mcp)
        #expect(secrets.accounts.count == 2)
        try store.remove(id: mcp.account.id)
        #expect(store.accounts.count == 1)
        #expect(secrets.accounts.count == 1)
        #expect(!secrets.accounts.contains(mcp.account.secretReferences[0]))
    }

    @Test func switchingSecretToPlainDeletesTheOldSecret() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: directory, secrets: secrets)
        let mcp = try mcpSubmission()
        try store.save(mcp)
        var draft = CustomAccountDraft(account: mcp.account)
        draft.headers[0].isSecret = false
        draft.headers[0].name = "X-Region"
        draft.headers[0].value = "plain"
        draft.headers[0].existingReference = nil
        try store.save(try #require(draft.build()))
        #expect(secrets.accounts.isEmpty)
    }

    @Test func setEnabledPersists() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: directory, secrets: secrets)
        let mcp = try mcpSubmission()
        try store.save(mcp)
        try store.setEnabled(false, for: mcp.account.id)
        let reloaded = makeStore(directory: directory, secrets: secrets)
        guard case .mcp(let config) = reloaded.accounts[0].kind else {
            Issue.record("expected mcp")
            return
        }
        #expect(!config.isEnabled)
    }

    @Test func unreadableFileIsKeptAndBlocksSaving() throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(atPath: directory) }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try "not json".write(toFile: directory + "/custom-accounts.json", atomically: true, encoding: .utf8)
        let store = makeStore(directory: directory, secrets: InMemorySecretStore())
        #expect(store.loadError != nil)
        #expect(throws: CustomAccountsError.blockedByUnreadableFile) { try store.save(try serviceSubmission()) }
        #expect(try String(contentsOfFile: directory + "/custom-accounts.json", encoding: .utf8) == "not json")
    }

    @Test func stdioCommandLineNeedsConfirmationOncePerLine() throws {
        let secrets = InMemorySecretStore()
        let store = makeStore(directory: makeDirectory(), secrets: secrets)
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Local"
        draft.command = "/bin/echo"
        draft.argumentEntries = [CustomDraftEntry(value: "hello world")]
        let account = try #require(draft.build()).account
        let line = try #require(store.commandLineNeedingConfirmation(for: account))
        #expect(line == "/bin/echo 'hello world'")
        store.confirmCommandLine(line)
        #expect(store.commandLineNeedingConfirmation(for: account) == nil)
        #expect(store.commandLineNeedingConfirmation(for: try mcpSubmission().account) == nil)
    }

    @Test func aCommandConfirmationSurvivesARelaunch() throws {
        let directory = makeDirectory()
        let secrets = InMemorySecretStore()
        makeStore(directory: directory, secrets: secrets).confirmCommandLine("node /path/to/server.js")
        let reloaded = makeStore(directory: directory, secrets: secrets)
        var draft = CustomAccountDraft(kind: .mcpStdio)
        draft.name = "Local"
        draft.command = "node"
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/server.js")]
        #expect(reloaded.commandLineNeedingConfirmation(for: try #require(draft.build()).account) == nil)
        draft.argumentEntries = [CustomDraftEntry(value: "/path/to/other.js")]
        #expect(reloaded.commandLineNeedingConfirmation(for: try #require(draft.build()).account) != nil)
    }
}
