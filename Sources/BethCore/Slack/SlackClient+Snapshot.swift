import Foundation

extension SlackClient {
    func load() async throws -> SlackSnapshot {
        let auth: SlackAuthWire = try await call("auth.test")
        let account = SlackAccount(userId: auth.userId, teamId: auth.teamId, teamName: auth.team ?? "", url: auth.url ?? "")
        let direct = try await listConversations(types: "im")
        let groups = try await listConversations(types: "mpim")
        let channels = direct.channels + groups.channels
        async let conversationPart = unreadConversations(from: channels, account: account)
        async let mentionPart = mentions(account: account)
        let (conversations, conversationProblems) = try await conversationPart
        let (foundMentions, mentionProblems) = try await mentionPart
        var problems = direct.isTruncated || groups.isTruncated ? [Self.truncatedListProblem] : []
        for problem in conversationProblems + mentionProblems where !problems.contains(problem) { problems.append(problem) }
        return SlackSnapshot(
            account: account,
            conversations: conversations.sorted { ($0.date, $0.id) > ($1.date, $1.id) },
            mentions: foundMentions.sorted { ($0.date, $0.id) > ($1.date, $1.id) },
            problems: problems)
    }

    func listConversations(types: String) async throws -> (channels: [SlackChannelWire], isTruncated: Bool) {
        var channels: [SlackChannelWire] = []
        var cursor: String?
        for _ in 0..<Self.pageLimit {
            var query = ["types": types, "exclude_archived": "true", "limit": "200"]
            if let cursor { query["cursor"] = cursor }
            let page: SlackChannelListWire = try await call("users.conversations", query: query)
            channels += page.channels ?? []
            cursor = page.responseMetadata?.nextCursor.flatMap { $0.isEmpty ? nil : $0 }
            if cursor == nil { break }
        }
        return (channels, cursor != nil)
    }

    func unreadConversations(from channels: [SlackChannelWire], account: SlackAccount) async throws -> ([SlackUnreadConversation], [String]) {
        let recent = SlackUnreadSelector.candidates(channels, directLimit: Self.infoLimit, groupLimit: Self.groupInfoLimit)
        let unread = SlackUnreadSelector.unread(try await states(for: recent, ownUserId: account.userId))
        var problems: [String] = []
        var result: [SlackUnreadConversation] = []
        try await withThrowingTaskGroup(of: (SlackUnreadConversation, String?).self) { group in
            for state in unread {
                group.addTask { try await self.conversation(for: state, account: account) }
            }
            for try await (conversation, problem) in group {
                result.append(conversation)
                if let problem { problems.append(problem) }
            }
        }
        return (result, problems)
    }

    private func states(for channels: [SlackChannelWire], ownUserId: String) async throws -> [SlackChannelState] {
        try await withThrowingTaskGroup(of: SlackChannelState?.self) { group in
            for channel in channels {
                group.addTask { try await self.state(of: channel, ownUserId: ownUserId) }
            }
            var states: [SlackChannelState] = []
            for try await state in group {
                if let state { states.append(state) }
            }
            return states
        }
    }

    private func state(of channel: SlackChannelWire, ownUserId: String) async throws -> SlackChannelState? {
        let info: SlackChannelInfoWire
        do {
            info = try await call("conversations.info", query: ["channel": channel.id])
        } catch let error as SlackError where !error.isFatalForBatch && !Self.isScopeProblem(error) {
            return nil
        }
        let lastRead = SlackUnreadSelector.readCursor(info.channel.lastRead)
        let unreadCount: Int
        if let count = info.channel.unreadCountDisplay {
            unreadCount = count
        } else {
            unreadCount = try await groupUnreadCount(channelId: channel.id, since: lastRead, ownUserId: ownUserId)
        }
        return SlackChannelState(listed: channel, unreadCount: unreadCount, lastRead: lastRead)
    }

    private func groupUnreadCount(channelId: String, since lastRead: String, ownUserId: String) async throws -> Int {
        guard SlackTimestamp.value(lastRead) > 0 else { return 0 }
        let query = ["channel": channelId, "oldest": lastRead, "limit": String(Self.groupUnreadProbeLimit)]
        let history: SlackHistoryWire
        do {
            history = try await call("conversations.history", query: query)
        } catch let error as SlackError where !error.isFatalForBatch {
            return 0
        }
        return (history.messages ?? []).filter { $0.user != nil && $0.user != ownUserId && $0.subtype == nil }.count
    }

    static func isScopeProblem(_ error: SlackError) -> Bool {
        if case .missingScope = error { return true }
        return false
    }

    private func conversation(for state: SlackChannelState, account: SlackAccount) async throws -> (SlackUnreadConversation, String?) {
        let listed = state.listed
        let isGroup = listed.isMpim == true
        let link = SlackLinkPolicy.channelLink(teamId: account.teamId, channelId: listed.id) ?? URL(fileURLWithPath: "/")
        let title: String
        if isGroup {
            title = SlackNaming.groupMembers(fromName: listed.name ?? "")
        } else {
            title = try await displayName(forUserId: listed.user)
        }
        var conversation = SlackUnreadConversation(channelId: listed.id, kind: isGroup ? .groupMessage : .directMessage, title: title, link: link)
        conversation.unreadCount = state.unreadCount
        conversation.senderName = title
        conversation.preview = "New message"
        conversation.timestamp = String(SlackUnreadSelector.seconds(fromUpdated: listed.updated))
        do {
            let history: SlackHistoryWire = try await call(
                "conversations.history", query: ["channel": listed.id, "oldest": state.lastRead, "limit": String(Self.historyLimit)])
            if let latest = history.messages?.first {
                conversation.timestamp = latest.ts
                if latest.user != nil || latest.username != nil {
                    conversation.senderName = try await displayName(forUserId: latest.user, fallback: latest.username)
                }
                let text = try await readableText(latest.text)
                if !text.isEmpty { conversation.preview = text }
            }
            return (conversation, nil)
        } catch let error as SlackError {
            guard Self.isScopeProblem(error) else { throw error }
            return (conversation, error.message)
        }
    }

    func mentions(account: SlackAccount) async throws -> ([SlackMention], [String]) {
        let wire: SlackSearchWire
        do {
            wire = try await call(
                "search.messages",
                query: ["query": "<@\(account.userId)>", "sort": "timestamp", "sort_dir": "desc", "count": String(Self.mentionCount)])
        } catch let error as SlackError {
            guard Self.isScopeProblem(error) else { throw error }
            return ([], [error.message])
        }
        let matches = (wire.messages?.matches ?? []).filter { $0.user != account.userId }
        let cursors = await readCursors(forChannels: matches.map(\.channel.id))
        var result: [SlackMention] = []
        for match in matches {
            if let lastRead = cursors[match.channel.id], SlackTimestamp.value(lastRead) >= SlackTimestamp.value(match.ts) { continue }
            guard
                let link = SlackLinkPolicy.permalink(match.permalink ?? "")
                    ?? SlackLinkPolicy.channelLink(teamId: account.teamId, channelId: match.channel.id)
            else { continue }
            var mention = SlackMention(channelId: match.channel.id, timestamp: match.ts, link: link)
            mention.channelLabel = SlackNaming.channelLabel(
                name: match.channel.name, isDirect: match.channel.isIm == true, isGroup: match.channel.isMpim == true)
            mention.senderName = try await displayName(forUserId: match.user, fallback: match.username)
            mention.text = try await readableText(match.text)
            result.append(mention)
        }
        return (result, [])
    }
}
