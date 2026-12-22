import Foundation
import Synchronization

public protocol McpOAuthSessionEnding: Sendable {
    func endSession(for accountId: UUID) throws(McpAuthError)
}

private struct McpRefreshEntry {
    let token: UUID
    let generation: Int
    let task: Task<McpOAuthRecord, any Error>
}

private struct McpRefreshContext {
    let accountId: UUID
    let refreshToken: String?
    let generation: Int
}

public actor McpOAuthTokenProvider: McpOAuthSessionEnding {
    private let store: McpOAuthRecordStore
    private let tokens: McpTokenClient
    private let now: @Sendable () -> Date
    private let generations = Mutex<[UUID: Int]>([:])
    private var refreshes: [UUID: McpRefreshEntry] = [:]

    public init(store: McpOAuthRecordStore, http: any McpAuthHttp, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.now = now
        tokens = McpTokenClient(http: http, now: now)
    }

    public nonisolated func source(for accountId: UUID, resource: URL) -> any McpAccessTokenSource {
        McpOAuthTokenSource(provider: self, accountId: accountId, resource: McpAuthDiscovery.canonicalResource(resource))
    }

    public func isLoggedIn(accountId: UUID) -> Bool {
        store.hasRecord(for: accountId)
    }

    public func logOut(accountId: UUID) throws(McpAuthError) {
        cancelRefresh(accountId, startedBefore: Int.max)
        try endSession(for: accountId)
    }

    public nonisolated func endSession(for accountId: UUID) throws(McpAuthError) {
        let ended = try generations.withLock { (values) throws(McpAuthError) -> Int in
            values[accountId, default: 0] += 1
            try store.delete(for: accountId)
            return values[accountId, default: 0]
        }
        Task { await self.cancelRefresh(accountId, startedBefore: ended) }
    }

    private func cancelRefresh(_ accountId: UUID, startedBefore generation: Int) {
        guard let entry = refreshes[accountId], entry.generation < generation else { return }
        entry.task.cancel()
        refreshes[accountId] = nil
    }

    func accessToken(for accountId: UUID, resource: String) async throws -> String? {
        guard let record = try store.load(for: accountId) else { return nil }
        guard record.resource == resource else { throw McpAuthError.needsLogin }
        if record.isUsable(at: now()) { return record.accessToken }
        return try await refresh(accountId).accessToken
    }

    func storedAccessToken(for accountId: UUID, resource: String) -> String? {
        guard let record = try? store.load(for: accountId), record.resource == resource, record.isUsable(at: now()) else { return nil }
        return record.accessToken
    }

    func refreshedAccessToken(for accountId: UUID, resource: String, rejecting token: String) async throws -> String {
        guard let record = try store.load(for: accountId), record.resource == resource else { throw McpAuthError.needsLogin }
        if record.accessToken != token, record.isUsable(at: now()) { return record.accessToken }
        return try await refresh(accountId).accessToken
    }

    private func refresh(_ accountId: UUID) async throws -> McpOAuthRecord {
        if let running = refreshes[accountId] { return try await running.task.value }
        let token = UUID()
        let task = Task { try await self.performRefresh(accountId) }
        refreshes[accountId] = McpRefreshEntry(token: token, generation: generation(of: accountId), task: task)
        defer { if refreshes[accountId]?.token == token { refreshes[accountId] = nil } }
        return try await task.value
    }

    private func generation(of accountId: UUID) -> Int {
        generations.withLock { $0[accountId, default: 0] }
    }

    private func performRefresh(_ accountId: UUID) async throws -> McpOAuthRecord {
        let startedGeneration = generation(of: accountId)
        guard var record = try store.load(for: accountId) else { throw McpAuthError.needsLogin }
        guard let refreshToken = record.refreshToken, let endpoint = URL(string: record.tokenEndpoint),
            McpAuthUrlPolicy(resource: record.resource).permits(endpoint)
        else {
            try deleteIfCurrent(McpRefreshContext(accountId: accountId, refreshToken: record.refreshToken, generation: startedGeneration))
            throw McpAuthError.needsLogin
        }
        let grant = McpTokenGrant(
            kind: .refresh(token: refreshToken), endpoint: endpoint, clientId: record.clientId, clientSecret: record.clientSecret,
            resource: record.resource)
        let context = McpRefreshContext(accountId: accountId, refreshToken: refreshToken, generation: startedGeneration)
        let response: McpTokenResponse
        do {
            response = try await tokens.request(grant)
            try Task.checkCancellation()
        } catch McpAuthError.invalidGrant {
            try Task.checkCancellation()
            try deleteIfCurrent(context)
            throw McpAuthError.needsLogin
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw error
        }
        record.accessToken = response.accessToken
        record.refreshToken = response.refreshToken ?? refreshToken
        record.expiresAt = response.expiresAt
        record.lifetime = response.lifetime
        return try saveIfCurrent(record, context: context)
    }

    private func saveIfCurrent(_ record: McpOAuthRecord, context: McpRefreshContext) throws -> McpOAuthRecord {
        let accountId = context.accountId
        let generation = context.generation
        let saved = try generations.withLock { (values) throws(McpAuthError) -> Bool in
            guard values[accountId, default: 0] == generation, let current = try store.load(for: accountId),
                current.refreshToken == context.refreshToken
            else { return false }
            try store.save(record, for: accountId)
            return true
        }
        if saved { return record }
        guard self.generation(of: accountId) == generation, let current = try store.load(for: accountId) else { throw McpAuthError.needsLogin }
        return current
    }

    private func deleteIfCurrent(_ context: McpRefreshContext) throws {
        try generations.withLock { (values) throws(McpAuthError) in
            guard values[context.accountId, default: 0] == context.generation, let current = try store.load(for: context.accountId),
                current.refreshToken == context.refreshToken
            else { return }
            try store.delete(for: context.accountId)
        }
    }
}

struct McpOAuthTokenSource: McpAccessTokenSource {
    let provider: McpOAuthTokenProvider
    let accountId: UUID
    let resource: String

    func accessToken() async throws -> String? {
        try await provider.accessToken(for: accountId, resource: resource)
    }

    func storedAccessToken() async -> String? {
        await provider.storedAccessToken(for: accountId, resource: resource)
    }

    func refreshedAccessToken(rejecting token: String) async throws -> String {
        try await provider.refreshedAccessToken(for: accountId, resource: resource, rejecting: token)
    }
}
