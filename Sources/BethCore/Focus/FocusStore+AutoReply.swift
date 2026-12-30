import Foundation

struct FocusReplyJob {
    var incoming: SlackDirectMessage
    var senderUserId: String
    var channelId: String
    var ownerName: String?
    var focusStartedAt: Date?
}

struct FocusReplyRecord {
    var channelId: String
    var incomingTs: String
    var senderUserId: String
    var autoReplyTs: String
    var focusStartedAt: Date?
    var attemptedAt: Date
    var replyDigests: [String] = []
}

extension FocusStore {
    static let failureBackoff: TimeInterval = 300

    func replyToNewMessages(using client: any SlackDirectMessaging, context: FocusPollContext) async throws(SlackError) {
        let session = focusStartedAt
        let startedAt = session ?? dependencies.now()
        let ownUserId = context.account.userId
        let skippedChannelIds = handledChannelIds.union(pendingEntries.map(\.channelId))
        let listed = try await client.directChannelList()
        if listed.isTruncated { raise(.message(SlackClient.truncatedReplyProblem)) }
        let channels = listed.channels.filter { channel in
            FocusDirectMessageFilter.isEligible(channel, ownUserId: ownUserId) && !skippedChannelIds.contains(channel.id)
        }
        let due = channelsDueForScan(channels, startedAt: startedAt)
        for (channel, messages) in await fetchMessages(of: due, using: client) {
            guard !sendsAreBlocked else { return }
            let input = FocusScanInput(
                channel: channel, messages: messages, ownUserId: ownUserId, focusStartedAt: startedAt,
                dismissedThroughValue: dismissedThrough[channel.id].map(SlackTimestamp.value) ?? 0)
            let hadTrigger = FocusDirectMessageFilter.triggeringMessage(input) != nil
            await handle(input, context: context, using: (client, session))
            if !hadTrigger || pendingEntries.contains(where: { $0.channelId == channel.id }) {
                recordScan(of: channel, messages: messages)
            }
        }
    }

    private func fetchMessages(
        of fetches: [FocusChannelFetch], using client: any SlackDirectMessaging
    ) async -> [(SlackDirectChannel, [SlackDirectMessage])] {
        let outcome = await FocusDirectFetcher.fetch(fetches, using: client)
        if let failure = outcome.firstFailure { record(failure) }
        return outcome.messages
    }

    private func handle(
        _ input: FocusScanInput, context: FocusPollContext, using sender: (client: any SlackDirectMessaging, session: Date?)
    ) async {
        let client = sender.client
        let channelId = input.channel.id
        if let attempt = attempts[channelId], let replyTs = adoptedReplyTimestamp(for: attempt, in: input) {
            var record = FocusReplyRecord(
                channelId: channelId, incomingTs: attempt.incomingTs, senderUserId: attempt.incomingUserId, autoReplyTs: replyTs,
                focusStartedAt: sender.session, attemptedAt: dependencies.now())
            record.replyDigests = attempt.textDigests
            await register(record, client: client)
            return
        }
        guard !hasOwnMessageThisSession(input) else {
            attempts[channelId] = nil
            markHandled(channelId)
            return
        }
        if let attempt = attempts[channelId], attempt.isFromEarlierLaunch {
            var record = FocusReplyRecord(
                channelId: channelId, incomingTs: attempt.incomingTs, senderUserId: attempt.incomingUserId, autoReplyTs: attempt.incomingTs,
                focusStartedAt: sender.session, attemptedAt: dependencies.now())
            record.replyDigests = attempt.textDigests
            await register(record, client: client)
            return
        }
        guard let incoming = FocusDirectMessageFilter.triggeringMessage(input), let senderUserId = incoming.userId,
            canSend(to: channelId)
        else { return }
        let job = FocusReplyJob(
            incoming: incoming, senderUserId: senderUserId, channelId: channelId, ownerName: context.ownerName,
            focusStartedAt: sender.session)
        await sendReply(job, client: client)
    }

    private func adoptedReplyTimestamp(for attempt: FocusSendAttempt, in input: FocusScanInput) -> String? {
        let incomingValue = SlackTimestamp.value(attempt.incomingTs)
        return input.messages.first {
            $0.userId == input.ownUserId && attempt.textDigests.contains(FocusSendAttempt.digest(of: $0.text))
                && SlackTimestamp.value($0.ts) > incomingValue
        }?.ts
    }

    private func hasOwnMessageThisSession(_ input: FocusScanInput) -> Bool {
        let startedValue = input.focusStartedAt.timeIntervalSince1970
        return input.messages.contains { $0.userId == input.ownUserId && SlackTimestamp.value($0.ts) > startedValue }
    }

    private func markHandled(_ channelId: String) {
        guard handledChannelIds.insert(channelId).inserted else { return }
        persist()
    }

    private func canSend(to channelId: String) -> Bool {
        let current = dependencies.now()
        if let until = rateLimitedUntil, until > current { return false }
        if let until = channelBackoff[channelId], until > current { return false }
        return !sendsInFlight.contains(channelId)
    }

    private func sendReply(_ job: FocusReplyJob, client: any SlackDirectMessaging) async {
        guard isEnabled, !isYieldingToVacation, !sendsAreBlocked, focusStartedAt == job.focusStartedAt else { return }
        let timer = timerProblem == nil ? timerState : FocusTimerState.stopped
        let text = FocusReplyTemplate.text(for: replyContext(timer: timer, ownerName: job.ownerName))
        let previous = attempts[job.channelId]
        var attempt = FocusSendAttempt(
            textDigest: FocusSendAttempt.digest(of: text), incomingTs: previous?.incomingTs ?? job.incoming.ts,
            incomingUserId: job.senderUserId)
        attempt.earlierTextDigests = previous?.textDigests
        attempts[job.channelId] = attempt
        let attemptedAt = dependencies.now()
        persist()
        guard storageProblem == nil else { return }
        sendsInFlight.insert(job.channelId)
        defer { sendsInFlight.remove(job.channelId) }
        do {
            let replyTs = try await client.post(SlackOutgoingMessage(channelId: job.channelId, text: text))
            var record = FocusReplyRecord(
                channelId: job.channelId, incomingTs: job.incoming.ts, senderUserId: job.senderUserId, autoReplyTs: replyTs,
                focusStartedAt: job.focusStartedAt, attemptedAt: attemptedAt)
            record.replyDigests = attempt.textDigests
            await register(record, client: client)
        } catch {
            handleSendFailure(error, channelId: job.channelId, restoring: focusStartedAt == job.focusStartedAt ? previous : nil)
            persist()
        }
    }

    private func register(_ record: FocusReplyRecord, client: any SlackDirectMessaging) async {
        let name = String(ControlCharacterSanitizer.singleLine(await client.displayName(ofUserId: record.senderUserId)).prefix(80))
        var entry = FocusPendingEntry(
            channelId: record.channelId, incomingMessageTs: record.incomingTs, senderUserId: record.senderUserId,
            senderDisplayName: name.isEmpty ? "Someone" : name, autoReplyTs: record.autoReplyTs, createdAt: record.attemptedAt)
        entry.replyDigests = record.replyDigests
        pendingEntries.removeAll { $0.channelId == entry.channelId }
        pendingEntries.append(entry)
        pendingEntries = Array(pendingEntries.suffix(Self.maximumPendingEntries))
        attempts[record.channelId] = nil
        if isEnabled, focusStartedAt == record.focusStartedAt { handledChannelIds.insert(record.channelId) }
        persist()
        reconcile()
    }

    private func handleSendFailure(_ error: SlackError, channelId: String, restoring previous: FocusSendAttempt?) {
        let retryAt = dependencies.now().addingTimeInterval(Self.failureBackoff)
        switch error {
        case .missingScope:
            attempts[channelId] = previous
            blockSends(.needsSendScope)
        case .unauthorized:
            attempts[channelId] = previous
            record(error)
        case .rateLimited:
            attempts[channelId] = previous
            record(error)
        case .transport, .http, .decoding, .remote("fatal_error"), .remote("internal_error"):
            channelBackoff[channelId] = retryAt
            raise(.message(error.message))
        case .missingToken, .remote:
            attempts[channelId] = previous
            channelBackoff[channelId] = retryAt
            raise(.message(error.message))
        }
    }
}
