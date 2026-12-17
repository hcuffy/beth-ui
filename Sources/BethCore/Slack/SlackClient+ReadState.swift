import Foundation

extension SlackClient {
    func readCursors(forChannels channelIds: [String]) async -> [String: String] {
        await withTaskGroup(of: (String, String?).self) { group in
            for channelId in Set(channelIds) {
                group.addTask {
                    let info: SlackChannelInfoWire? = try? await self.call("conversations.info", query: ["channel": channelId])
                    return (channelId, info?.channel.lastRead)
                }
            }
            var cursors: [String: String] = [:]
            for await (channelId, lastRead) in group {
                if let lastRead { cursors[channelId] = lastRead }
            }
            return cursors
        }
    }

    public func markRead(channelId: String, timestamp: String) async throws(SlackError) {
        guard Self.isChannelId(channelId), Self.isTimestamp(timestamp) else { throw .remote(code: "invalid_arguments") }
        do {
            let info: SlackChannelInfoWire = try await call("conversations.info", query: ["channel": channelId])
            if let lastRead = info.channel.lastRead, SlackTimestamp.value(lastRead) >= SlackTimestamp.value(timestamp) { return }
            let _: SlackEnvelope = try await perform(try makePostRequest("conversations.mark", form: ["channel": channelId, "ts": timestamp]))
        } catch {
            throw Self.slackError(error)
        }
    }

    private static func isChannelId(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 32 && text.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
    }

    private static func isTimestamp(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count) else { return false }
        return parts.allSatisfy { !$0.isEmpty && $0.count <= 16 && $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }
}
