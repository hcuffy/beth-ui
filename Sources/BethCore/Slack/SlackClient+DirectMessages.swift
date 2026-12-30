import Foundation

private struct SlackPostBody: Encodable {
    var channel: String
    var text: String
    var unfurlLinks = false
    var unfurlMedia = false
    var threadTs: String?

    enum CodingKeys: String, CodingKey {
        case channel
        case text
        case unfurlLinks = "unfurl_links"
        case unfurlMedia = "unfurl_media"
        case threadTs = "thread_ts"
    }
}

extension SlackClient: SlackDirectMessaging {
    static let directHistoryLimit = 200

    public func account() async throws(SlackError) -> SlackAccount {
        do {
            let request = try makeRequest("auth.test", query: [:])
            let response = try await semaphore.withPermit { [transport] in try await transport.send(request) }
            let auth: SlackAuthWire = try Self.decode(response)
            users.ownTeamId = auth.teamId
            return SlackAccount(
                userId: auth.userId, teamId: auth.teamId, teamName: auth.team ?? "", url: auth.url ?? "",
                grantedScopes: Self.scopes(in: response))
        } catch {
            throw Self.slackError(error)
        }
    }

    static func scopes(in response: TaskHttpResponse) -> Set<String>? {
        guard let header = response.headers["x-oauth-scopes"] else { return nil }
        let scopes = header.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return scopes.isEmpty ? nil : Set(scopes)
    }

    public func firstName(ofUserId userId: String) async -> String? {
        guard let info: SlackUserInfoWire = try? await call("users.info", query: ["user": userId]) else { return nil }
        let candidates = [info.user.profile?.realName, info.user.realName, info.user.profile?.displayName]
        for candidate in candidates {
            let word = candidate.map(ControlCharacterSanitizer.singleLine)?.split(separator: " ").first.map(String.init) ?? ""
            if !word.isEmpty { return String(word.prefix(40)) }
        }
        return nil
    }

    public func displayName(ofUserId userId: String) async -> String {
        (try? await displayName(forUserId: userId)) ?? "Unknown"
    }

    public func directChannelList() async throws(SlackError) -> SlackDirectChannelList {
        do {
            let listed = try await listConversations(types: "im")
            let direct = listed.channels.filter { $0.isMpim != true && $0.id.hasPrefix("D") }
            let marked = await externalMarked(SlackUnreadSelector.mostRecent(direct, limit: Self.infoLimit))
            return SlackDirectChannelList(channels: marked, isTruncated: listed.isTruncated)
        } catch {
            throw Self.slackError(error)
        }
    }

    public func messages(in channelId: String, since timestamp: String) async throws(SlackError) -> [SlackDirectMessage] {
        do {
            let history: SlackHistoryWire = try await call(
                "conversations.history", query: ["channel": channelId, "oldest": timestamp, "limit": String(Self.directHistoryLimit)])
            return (history.messages ?? []).map(Self.directMessage)
        } catch {
            throw Self.slackError(error)
        }
    }

    static func directMessage(_ wire: SlackMessageWire) -> SlackDirectMessage {
        SlackDirectMessage(ts: wire.ts, userId: wire.user, botId: wire.botId, appId: wire.appId, subtype: wire.subtype, text: wire.text ?? "")
    }

    public func post(_ message: SlackOutgoingMessage) async throws(SlackError) -> String {
        do {
            var request = try makeRequest("chat.postMessage", query: [:])
            request.httpMethod = "POST"
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(SlackPostBody(channel: message.channelId, text: message.text, threadTs: message.threadTs))
            let posted: SlackPostMessageWire = try await perform(request)
            guard let timestamp = posted.ts, !timestamp.isEmpty else { throw SlackError.decoding(message: "missing message timestamp") }
            return timestamp
        } catch {
            throw Self.slackError(error)
        }
    }
}
