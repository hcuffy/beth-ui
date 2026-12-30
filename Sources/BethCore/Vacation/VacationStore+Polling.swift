import Foundation

extension VacationStore {
    public func poll() async {
        load()
        guard supervisor.isAllowed(.vacation), !expireIfNeeded(), isEnabled, storageProblem == nil, !isPolling else { return }
        isPolling = true
        pollProblem = nil
        await runPoll()
        if !sendsAreBlocked { slackProblem = isEnabled ? pollProblem : nil }
        isPolling = false
        guard isRetryPending else { return }
        isRetryPending = false
        resetForRetry()
        await poll()
    }

    private func runPoll() async {
        guard !isRateLimited else {
            raiseRateLimitProblem()
            return
        }
        guard let client = dependencies.makeClient() else {
            account = nil
            raise(.notConnected)
            return
        }
        let resolved: SlackAccount
        do {
            resolved = try await resolveAccount(client)
        } catch {
            record(error)
            return
        }
        let poll = VacationPollContext(client: client, account: resolved, session: sessionId)
        guard canContinue(poll.session) else { return }
        do {
            try await replyToDirectMessages(poll)
        } catch {
            record(error)
        }
        guard canContinue(poll.session), mentionsNote == nil else { return }
        do {
            try await replyToMentions(poll)
        } catch {
            if case .missingScope = error {
                mentionsNote = Self.mentionsScopeNote
            } else {
                record(error)
            }
        }
    }

    static let mentionsScopeNote = "Direct messages are answered. Mentions need the Slack search:read scope."
    static let searchScope = "search:read"

    func canContinue(_ session: Int) -> Bool {
        session == sessionId && isActive && !sendsAreBlocked && storageProblem == nil
    }

    var isRateLimited: Bool {
        rateLimitedUntil.map { $0 > dependencies.now() } ?? false
    }

    func hasReplied(_ key: String) -> Bool {
        replied.contains { $0.key == key }
    }

    func markReplied(_ key: String, session: Int) {
        guard session == sessionId else { return }
        attempts[key] = nil
        guard !hasReplied(key) else { return }
        replied.append(VacationRepliedEntry(key: key, repliedAt: dependencies.now()))
        replied = Array(replied.suffix(Self.maximumRepliedEntries))
        persist()
    }

    private func resolveAccount(_ client: any SlackVacationMessaging) async throws(SlackError) -> SlackAccount {
        if let account { return account }
        let resolved = try await client.account()
        if let scopes = resolved.grantedScopes {
            if !scopes.contains(FocusStore.sendScope) { blockSends(.needsSendScope) }
            mentionsNote = scopes.contains(Self.searchScope) ? nil : Self.mentionsScopeNote
        }
        account = resolved
        return resolved
    }

    private func replyToDirectMessages(_ poll: VacationPollContext) async throws(SlackError) {
        let (client, account) = (poll.client, poll.account)
        let started = startedAt ?? dependencies.now()
        let listed = try await client.directChannelList()
        if listed.isTruncated { raise(.message(SlackClient.truncatedReplyProblem)) }
        let channels = listed.channels.filter { channel in
            FocusDirectMessageFilter.isEligible(channel, ownUserId: account.userId) && !hasReplied(VacationReplyKey.direct(channel.id))
        }
        let due = FocusChannelPlanner.due(
            channels, scans: channelScans, window: FocusScanWindow(startedAt: started, now: dependencies.now()))
        let outcome = await FocusDirectFetcher.fetch(due, using: client)
        if let failure = outcome.firstFailure { record(failure) }
        for (channel, messages) in outcome.messages {
            guard canContinue(poll.session) else { return }
            let input = FocusScanInput(channel: channel, messages: messages, ownUserId: account.userId, focusStartedAt: started)
            await handle(input, poll: poll)
        }
    }

    private func handle(_ input: FocusScanInput, poll: VacationPollContext) async {
        let channel = input.channel
        let key = VacationReplyKey.direct(channel.id)
        if let attempt = attempts[key], adopts(attempt, in: input.messages, ownUserId: input.ownUserId) {
            markReplied(key, session: poll.session)
            recordScan(of: channel, messages: input.messages)
            return
        }
        guard let incoming = FocusDirectMessageFilter.triggeringMessage(input) else {
            recordScan(of: channel, messages: input.messages)
            return
        }
        guard canSend(key) else { return }
        await send(VacationReply(key: key, channelId: channel.id, incomingTs: incoming.ts), poll: poll)
        if hasReplied(key) { recordScan(of: channel, messages: input.messages) }
    }

    private func adopts(_ attempt: VacationSendAttempt, in messages: [SlackDirectMessage], ownUserId: String) -> Bool {
        let incomingValue = SlackTimestamp.value(attempt.incomingTs)
        return messages.contains {
            $0.userId == ownUserId && $0.text == attempt.text && SlackTimestamp.value($0.ts) > incomingValue
        }
    }

    private func replyToMentions(_ poll: VacationPollContext) async throws(SlackError) {
        let (client, account) = (poll.client, poll.account)
        let started = startedAt ?? dependencies.now()
        let mentions = try await client.mentionMessages(ofUserId: account.userId, since: started).sorted {
            SlackTimestamp.value($0.ts) < SlackTimestamp.value($1.ts)
        }
        for mention in mentions {
            guard canContinue(poll.session) else { return }
            let key = VacationReplyKey.thread(channelId: mention.channelId, rootTs: mention.threadRoot)
            let mentionId = "\(key):\(mention.ts)"
            guard VacationMentionFilter.isEligible(mention, ownUserId: account.userId, startedAt: started), !hasReplied(key), canSend(key),
                !answeredMentions.contains(mentionId)
            else { continue }
            let state: VacationThreadState
            do {
                state = try await threadState(of: mention, poll: poll)
            } catch {
                record(error)
                if case .rateLimited = error { return }
                continue
            }
            guard canContinue(poll.session) else { return }
            if state == .delivered {
                markReplied(key, session: poll.session)
                continue
            }
            if state == .answered {
                answeredMentions.insert(mentionId)
                continue
            }
            var reply = VacationReply(key: key, channelId: mention.channelId, incomingTs: mention.ts, threadTs: mention.threadRoot)
            reply.isThreadVerified = state == .unanswered
            await send(reply, poll: poll)
        }
    }

    private func threadState(of mention: SlackMentionMessage, poll: VacationPollContext) async throws(SlackError) -> VacationThreadState {
        let attempt = attempts[VacationReplyKey.thread(channelId: mention.channelId, rootTs: mention.threadRoot)]
        let since = [mention.ts, attempt?.incomingTs].compactMap(\.self).min { SlackTimestamp.value($0) < SlackTimestamp.value($1) }
        do {
            let messages = try await poll.client.threadMessages(in: mention.channelId, rootTs: mention.threadRoot, since: since ?? mention.ts)
            if let attempt, adopts(attempt, in: messages, ownUserId: poll.account.userId) { return .delivered }
            let mentionedAt = SlackTimestamp.value(mention.ts)
            let isAnswered = messages.contains { $0.userId == poll.account.userId && SlackTimestamp.value($0.ts) > mentionedAt }
            return isAnswered ? .answered : .unanswered
        } catch {
            guard case .missingScope = error else { throw error }
            return .unverifiable
        }
    }

    private func recordScan(of channel: SlackDirectChannel, messages: [SlackDirectMessage]) {
        let newest = messages.map { SlackTimestamp.value($0.ts) }.max() ?? 0
        let previous = channelScans[channel.id]?.lastMessageValue ?? 0
        channelScans[channel.id] = FocusChannelScan(
            updated: channel.updated, lastMessageValue: max(previous, newest), scannedAt: dependencies.now())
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
            account = nil
            blockSends(.message(error.message))
        case .rateLimited(let seconds):
            rateLimitedUntil = dependencies.now().addingTimeInterval(TimeInterval(min(seconds ?? 60, 3600)))
            raise(.message(error.message))
        default: raise(.message(error.message))
        }
    }

    private func raiseRateLimitProblem() {
        guard let until = rateLimitedUntil else { return }
        let remaining = max(1, Int(until.timeIntervalSince(dependencies.now()).rounded(.up)))
        raise(.message(SlackError.rateLimited(retryAfterSeconds: remaining).message))
    }
}
