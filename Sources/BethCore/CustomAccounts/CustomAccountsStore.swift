import CryptoKit
import Foundation
import Observation

@MainActor
@Observable
public final class CustomAccountsStore {
    public private(set) var accounts: [CustomAccount] = []
    public private(set) var loadError: String?
    public private(set) var testResults: [UUID: CustomTestResult] = [:]
    public private(set) var testingIds: Set<UUID> = []

    @ObservationIgnored private let storage: CustomAccountsStorage
    @ObservationIgnored private let secretStore: any SecretStore
    @ObservationIgnored private let tester: CustomAccountTester
    @ObservationIgnored public var oauthSessions: (any McpOAuthSessionEnding)?
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private var confirmedCommandHashes: Set<String> = []

    public init(storage: CustomAccountsStorage, secretStore: any SecretStore, tester: CustomAccountTester) {
        self.storage = storage
        self.secretStore = secretStore
        self.tester = tester
    }

    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        confirmedCommandHashes = storage.loadConfirmedCommands()
        do {
            accounts = try migratingSecrets(try storage.load())
        } catch CustomAccountsError.secretFailed {
            loadError = "custom-accounts.json contains secrets that could not be moved to the Keychain. It is left untouched."
        } catch CustomAccountsError.unsupportedVersion(let version) {
            loadError = "custom-accounts.json was written by a newer Beth (version \(version)). It is left untouched."
        } catch {
            loadError = "custom-accounts.json could not be read. It is left untouched."
        }
    }

    private func migratingSecrets(_ loaded: [CustomAccount]) throws -> [CustomAccount] {
        let migration = CustomSecretMigration.migrate(loaded)
        guard !migration.secrets.isEmpty else { return loaded }
        for (reference, secret) in migration.secrets {
            do {
                try secretStore.saveSecret(secret, account: reference)
            } catch {
                throw CustomAccountsError.secretFailed("\(error)")
            }
        }
        try storage.save(migration.accounts)
        return migration.accounts
    }

    public var services: [CustomAccount] { accounts.filter { if case .service = $0.kind { true } else { false } } }
    public var mcpServers: [CustomAccount] { accounts.filter { if case .mcp = $0.kind { true } else { false } } }

    public func hasStoredSecret(reference: String) -> Bool {
        secretStore.hasSecret(account: reference)
    }

    public func save(_ submission: CustomAccountSubmission) throws {
        load()
        guard loadError == nil else { throw CustomAccountsError.blockedByUnreadableFile }
        if let field = CustomSecretPolicy.plainViolation(in: submission.account) {
            throw CustomAccountsError.secretInPlainText(account: submission.account.name, field: field)
        }
        for (reference, secret) in submission.secrets {
            do {
                try secretStore.saveSecret(secret, account: reference)
            } catch {
                throw CustomAccountsError.secretFailed("\(error)")
            }
        }
        var updated = accounts
        var orphaned: [String] = []
        if let index = updated.firstIndex(where: { $0.id == submission.account.id }) {
            let kept = Set(submission.account.secretReferences)
            orphaned = updated[index].secretReferences.filter { !kept.contains($0) }
            updated[index] = submission.account
        } else {
            updated.append(submission.account)
        }
        try storage.save(updated)
        accounts = updated
        testResults[submission.account.id] = nil
        for reference in orphaned { try? secretStore.deleteSecret(account: reference) }
    }

    public func remove(id: UUID) throws {
        load()
        guard loadError == nil else { throw CustomAccountsError.blockedByUnreadableFile }
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        var failure: CustomAccountsError?
        for reference in account.secretReferences {
            do {
                try secretStore.deleteSecret(account: reference)
            } catch {
                failure = .secretFailed("\(error)")
            }
        }
        do {
            if let oauthSessions {
                try oauthSessions.endSession(for: id)
            } else {
                try McpOAuthRecordStore(secretStore: secretStore).delete(for: id)
            }
        } catch {
            failure = .secretFailed("\(error)")
        }
        if let failure { throw failure }
        let updated = accounts.filter { $0.id != id }
        try storage.save(updated)
        accounts = updated
        testResults[id] = nil
    }

    public func setEnabled(_ isEnabled: Bool, for id: UUID) throws {
        guard let account = accounts.first(where: { $0.id == id }), case .mcp(var config) = account.kind else { return }
        config.isEnabled = isEnabled
        var changed = account
        changed.kind = .mcp(config)
        try save(CustomAccountSubmission(account: changed, secrets: [:]))
    }

    public func test(id: UUID) async {
        guard let account = accounts.first(where: { $0.id == id }), !testingIds.contains(id) else { return }
        testingIds.insert(id)
        let result = await tester.run(CustomAccountSubmission(account: account, secrets: [:]))
        testingIds.remove(id)
        testResults[id] = result
    }

    public func runTest(_ submission: CustomAccountSubmission) async -> CustomTestResult {
        await tester.run(submission)
    }

    public func commandLineNeedingConfirmation(for account: CustomAccount) -> String? {
        guard case .mcp(let config) = account.kind, case .stdio(let command, let arguments, _) = config.transport else { return nil }
        let line = McpCommandLine.display(command: command, arguments: arguments)
        return confirmedCommandHashes.contains(Self.hash(line)) ? nil : line
    }

    public func confirmCommandLine(_ line: String) {
        load()
        confirmedCommandHashes.insert(Self.hash(line))
        try? storage.saveConfirmedCommands(confirmedCommandHashes)
    }

    private static func hash(_ line: String) -> String {
        SHA256.hash(data: Data(line.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
