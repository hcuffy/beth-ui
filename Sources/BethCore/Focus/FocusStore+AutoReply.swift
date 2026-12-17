import Foundation

struct FocusReplyJob {
    var incoming: SlackDirectMessage
    var senderUserId: String
    var channelId: String
    var ownerName: String?
}

struct FocusReplyRecord {
    var channelId: String
    var incomingTs: String
    var senderUserId: String
    var autoReplyTs: String
}

extension FocusStore {
    static let failureBackoff: TimeInterval = 300

    func replyToNewMessages(using client: any SlackDirectMessaging, context: FocusPollContext) async throws(SlackError) {
        let startedAt = focusStartedAt ?? dependencies.now()
        let ownUserId = context.account.userId
        let pendingChannelIds = Set(pendingEntries.map(\.channelId))
        let channels = try await client.directChannels().filter { channel in
            FocusDirectMessageFilter.isEligible(channel, ownUserId: ownUserId) && !pendingChannelIds.contains(channel.id)
        }
        let since = String(format: "%.6f", startedAt.timeIntervalSince1970)
        for (channel, messages) in await fetchMessages(of: channels, using: client, since: since) {
            guard !sendsAreBlocked else { return }
            let input = FocusScanInput(channel: channel, messages: messages, ownUserId: ownUserId, focusStartedAt: startedAt)
            await handle(input, context: context, client: client)
        }
    }

    private func fetchMessages(
        of channels: [SlackDirectChannel], using client: any SlackDirectMessaging, since: String
    ) async -> [(SlackDirectChannel, [SlackDirectMessage])] {
        var fetched: [(Int, SlackDirectChannel, [SlackDirectMessage])] = []
        var firstFailure: SlackError?
        await withTaskGroup(of: (Int, SlackDirectChannel, Result<[SlackDirectMessage], SlackError>).self) { group in
            for (index, channel) in channels.enumerated() {
                group.addTask {
                    do throws(SlackError) {
                        return (index, channel, .success(try await client.messages(in: channel.id, since: since)))
                    } catch {
                        return (index, channel, .failure(error))
                    }
                }
            }
            for await (index, channel, result) in group {
                switch result {
                case .success(let messages): fetched.append((index, channel, messages))
                case .failure(let error): firstFailure = firstFailure ?? error
                }
            }
        }
        if let firstFailure { record(firstFailure) }
        return fetched.sorted { $0.0 < $1.0 }.map { ($0.1, $0.2) }
    }

    private func handle(_ input: FocusScanInput, context: FocusPollContext, client: any SlackDirectMessaging) async {
        let channelId = input.channel.id
        if let attempt = attempts[channelId], let replyTs = adoptedReplyTimestamp(for: attempt, in: input) {
            let record = FocusReplyRecord(
                channelId: channelId, incomingTs: attempt.incomingTs, senderUserId: attempt.incomingUserId, autoReplyTs: replyTs)
            await register(record, client: client)
            return
        }
        guard let incoming = FocusDirectMessageFilter.triggeringMessage(input), let senderUserId = incoming.userId,
            canSend(to: channelId)
        else { return }
        let job = FocusReplyJob(incoming: incoming, senderUserId: senderUserId, channelId: channelId, ownerName: context.ownerName)
        await sendReply(job, client: client)
    }

    private func adoptedReplyTimestamp(for attempt: FocusSendAttempt, in input: FocusScanInput) -> String? {
        let incomingValue = SlackTimestamp.value(attempt.incomingTs)
        return input.messages.first {
            $0.userId == input.ownUserId && $0.text == attempt.text && SlackTimestamp.value($0.ts) > incomingValue
        }?.ts
    }

    private func canSend(to channelId: String) -> Bool {
        let current = dependencies.now()
        if let until = rateLimitedUntil, until > current { return false }
        if let until = channelBackoff[channelId], until > current { return false }
        return !sendsInFlight.contains(channelId)
    }

    private func sendReply(_ job: FocusReplyJob, client: any SlackDirectMessaging) async {
        sendsInFlight.insert(job.channelId)
        defer { sendsInFlight.remove(job.channelId) }
        let timer = timerProblem == nil ? timerState : FocusTimerState.stopped
        let text = FocusReplyTemplate.text(for: FocusReplyContext(timer: timer, ownerName: job.ownerName, timeZone: dependencies.timeZone))
        attempts[job.channelId] = FocusSendAttempt(text: text, incomingTs: job.incoming.ts, incomingUserId: job.senderUserId)
        do {
            let replyTs = try await client.post(SlackOutgoingMessage(channelId: job.channelId, text: text))
            let record = FocusReplyRecord(
                channelId: job.channelId, incomingTs: job.incoming.ts, senderUserId: job.senderUserId, autoReplyTs: replyTs)
            await register(record, client: client)
        } catch {
            handleSendFailure(error, channelId: job.channelId)
        }
    }

    private func register(_ record: FocusReplyRecord, client: any SlackDirectMessaging) async {
        let name = String(ControlCharacterSanitizer.singleLine(await client.displayName(ofUserId: record.senderUserId)).prefix(80))
        let entry = FocusPendingEntry(
            channelId: record.channelId, incomingMessageTs: record.incomingTs, senderUserId: record.senderUserId,
            senderDisplayName: name.isEmpty ? "Someone" : name, autoReplyTs: record.autoReplyTs, createdAt: dependencies.now())
        pendingEntries.removeAll { $0.channelId == entry.channelId }
        pendingEntries.append(entry)
        attempts[record.channelId] = nil
        persist()
        reconcile()
    }

    private func handleSendFailure(_ error: SlackError, channelId: String) {
        let retryAt = dependencies.now().addingTimeInterval(Self.failureBackoff)
        switch error {
        case .missingScope:
            attempts[channelId] = nil
            blockSends(.needsSendScope)
        case .unauthorized:
            attempts[channelId] = nil
            record(error)
        case .rateLimited:
            attempts[channelId] = nil
            record(error)
        case .transport, .http, .decoding:
            channelBackoff[channelId] = retryAt
            raise(.message(error.message))
        case .missingToken, .remote:
            attempts[channelId] = nil
            channelBackoff[channelId] = retryAt
            raise(.message(error.message))
        }
    }
}
