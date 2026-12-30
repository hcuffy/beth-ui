import Foundation

extension VacationStore {
    func canSend(_ key: String) -> Bool {
        let current = dependencies.now()
        if let until = rateLimitedUntil, until > current { return false }
        if let until = backoff[key], until > current { return false }
        return !sendsInFlight.contains(key)
    }

    func send(_ reply: VacationReply, poll: VacationPollContext) async {
        let text = VacationReplyTemplate.text(for: replyContext)
        let previous = attempts[reply.key]
        let count = (previous?.count ?? 0) + 1
        attempts[reply.key] = VacationSendAttempt(text: text, incomingTs: reply.incomingTs, count: count)
        persist()
        guard storageProblem == nil else { return }
        sendsInFlight.insert(reply.key)
        defer { sendsInFlight.remove(reply.key) }
        do {
            _ = try await poll.client.post(SlackOutgoingMessage(channelId: reply.channelId, text: text, threadTs: reply.threadTs))
            markReplied(reply.key, session: poll.session)
        } catch {
            guard poll.session == sessionId else { return }
            handleSendFailure(error, reply: reply, previous: previous)
            persist()
        }
    }

    private func handleSendFailure(_ error: SlackError, reply: VacationReply, previous: VacationSendAttempt?) {
        let key = reply.key
        let retryAt = dependencies.now().addingTimeInterval(Self.failureBackoff)
        switch error {
        case .missingScope:
            attempts[key] = previous
            blockSends(.needsSendScope)
        case .unauthorized, .rateLimited:
            attempts[key] = previous
            record(error)
        case .transport, .http, .decoding, .remote("fatal_error"), .remote("internal_error"):
            backoff[key] = retryAt
            raise(.message(error.message))
            giveUpOnUnclearMention(reply)
        case .missingToken, .remote:
            attempts[key] = previous
            backoff[key] = retryAt
            raise(.message(error.message))
        }
    }

    private func giveUpOnUnclearMention(_ reply: VacationReply) {
        guard reply.threadTs != nil else { return }
        let count = attempts[reply.key]?.count ?? 0
        guard !reply.isThreadVerified || count >= Self.maximumMentionAttempts else { return }
        markReplied(reply.key, session: sessionId)
    }
}
