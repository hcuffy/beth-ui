import Foundation

extension FocusStore {
    public func poll() async {
        load()
        guard isActive, storageProblem == nil, !isPolling else { return }
        isPolling = true
        pollProblem = nil
        await runPoll()
        if !sendsAreBlocked { slackProblem = isEnabled ? pollProblem : nil }
        isPolling = false
        guard isRetryPending else { return }
        isRetryPending = false
        resetProblems()
        await poll()
    }

    private func runPoll() async {
        guard !isRateLimited else {
            raiseRateLimitProblem()
            return
        }
        guard let client = dependencies.makeClient() else {
            context = nil
            raise(.notConnected)
            return
        }
        do {
            let resolved = try await resolveContext(client)
            await removeAnswered(using: client, ownUserId: resolved.account.userId)
            guard isEnabled, !sendsAreBlocked else { return }
            guard !isYieldingToVacation else {
                holdFocusStart()
                return
            }
            try await replyToNewMessages(using: client, context: resolved)
        } catch {
            record(error)
        }
    }

    func resolveContext(_ client: any SlackDirectMessaging) async throws(SlackError) -> FocusPollContext {
        if let context { return context }
        let account = try await client.account()
        if let scopes = account.grantedScopes, !scopes.contains(Self.sendScope) { blockSends(.needsSendScope) }
        let resolved = FocusPollContext(account: account, ownerName: await client.firstName(ofUserId: account.userId))
        context = resolved
        if teamId != account.teamId {
            teamId = account.teamId
            persist()
        }
        return resolved
    }

    @discardableResult
    func removeAnswered(using client: any SlackDirectMessaging, ownUserId: String) async -> Int {
        var answered = Set<String>()
        var answeredThisSession = Set<String>()
        let session = focusStartedAt
        for entry in pendingEntries {
            guard !isRateLimited else { break }
            do {
                let messages = try await client.messages(in: entry.channelId, since: entry.incomingMessageTs)
                guard FocusReplyCheck.hasReplied(entry, in: messages, ownUserId: ownUserId) else { continue }
                answered.insert(entry.channelId)
                if hasRepliedThisSession(entry, in: messages, ownUserId: ownUserId) { answeredThisSession.insert(entry.channelId) }
            } catch {
                guard case .rateLimited = error else { continue }
                record(error)
                break
            }
        }
        guard !answered.isEmpty else { return 0 }
        pendingEntries.removeAll { answered.contains($0.channelId) }
        if isEnabled, focusStartedAt == session { handledChannelIds.formUnion(answeredThisSession) }
        if pendingEntries.isEmpty { isReminderActive = false }
        persist()
        reconcile()
        return answered.count
    }

    private func hasRepliedThisSession(_ entry: FocusPendingEntry, in messages: [SlackDirectMessage], ownUserId: String) -> Bool {
        guard isEnabled, let focusStartedAt else { return false }
        let ownMessages = messages.filter { SlackTimestamp.value($0.ts) > focusStartedAt.timeIntervalSince1970 }
        return FocusReplyCheck.hasReplied(entry, in: ownMessages, ownUserId: ownUserId)
    }

    func handleSwitch() async {
        isReminderActive = false
        if let client = dependencies.makeClient(), let resolved = try? await resolveContext(client) {
            await removeAnswered(using: client, ownUserId: resolved.account.userId)
        }
        guard !pendingEntries.isEmpty else { return }
        let current = dependencies.now()
        for index in pendingEntries.indices { pendingEntries[index].lastNudgedAt = current }
        persist()
        isReminderActive = true
        let names = pendingEntries.map(\.senderDisplayName)
        guard let phrase = FocusReminderPhrase.text(names: names) else { return }
        onReminder?(FocusReminder(names: names, phrase: phrase))
    }

    func raise(_ problem: FocusSlackProblem) {
        pollProblem = problem
    }

    func blockSends(_ problem: FocusSlackProblem) {
        sendsAreBlocked = true
        slackProblem = problem
        pollProblem = problem
    }

    func record(_ error: SlackError) {
        switch error {
        case .missingToken: raise(.notConnected)
        case .unauthorized:
            context = nil
            blockSends(.message(error.message))
        case .rateLimited(let seconds):
            rateLimitedUntil = dependencies.now().addingTimeInterval(TimeInterval(min(seconds ?? 60, 3600)))
            raise(.message(error.message))
        default: raise(.message(error.message))
        }
    }
}
