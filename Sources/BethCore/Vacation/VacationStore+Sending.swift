import Foundation

extension VacationStore {
    func canSend(_ key: String) -> Bool {
        let current = dependencies.now()
        if let until = rateLimitedUntil, until > current { return false }
        if let until = backoff[key], until > current { return false }
        return !sendsInFlight.contains(key)
    }

    func send(_ reply: VacationReply, poll: VacationPollContext) async {
        sendsInFlight.insert(reply.key)
        defer { sendsInFlight.remove(reply.key) }
        let text = VacationReplyTemplate.text(for: replyContext)
        attempts[reply.key] = VacationSendAttempt(text: text, incomingTs: reply.incomingTs)
        do {
            _ = try await poll.client.post(SlackOutgoingMessage(channelId: reply.channelId, text: text, threadTs: reply.threadTs))
            markReplied(reply.key, session: poll.session)
        } catch {
            guard poll.session == sessionId else { return }
            handleSendFailure(error, key: reply.key)
        }
    }

    private func handleSendFailure(_ error: SlackError, key: String) {
        let retryAt = dependencies.now().addingTimeInterval(Self.failureBackoff)
        switch error {
        case .missingScope:
            attempts[key] = nil
            blockSends(.needsSendScope)
        case .unauthorized, .rateLimited:
            attempts[key] = nil
            record(error)
        case .transport, .http, .decoding:
            backoff[key] = retryAt
            raise(.message(error.message))
        case .missingToken, .remote:
            attempts[key] = nil
            backoff[key] = retryAt
            raise(.message(error.message))
        }
    }
}
