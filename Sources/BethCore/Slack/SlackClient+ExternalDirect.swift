import Foundation

extension SlackClient {
    func externalMarked(_ wires: [SlackChannelWire]) async -> [SlackDirectChannel] {
        let ownTeamId = await resolvedOwnTeamId()
        return await withTaskGroup(of: (Int, SlackDirectChannel).self) { group in
            for (index, wire) in wires.enumerated() {
                group.addTask {
                    var channel = SlackDirectChannel(id: wire.id, userId: wire.user, updated: SlackUnreadSelector.seconds(fromUpdated: wire.updated))
                    channel.isExtShared = await self.isExternal(wire, ownTeamId: ownTeamId)
                    return (index, channel)
                }
            }
            var marked: [(Int, SlackDirectChannel)] = []
            for await pair in group { marked.append(pair) }
            return marked.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private func resolvedOwnTeamId() async -> String? {
        if let known = users.ownTeamId { return known }
        return try? await account().teamId
    }

    private func isExternal(_ wire: SlackChannelWire, ownTeamId: String?) async -> Bool {
        if wire.isExtShared == true || wire.isShared == true { return true }
        if let ownTeamId, let contextTeamId = wire.contextTeamId, contextTeamId != ownTeamId { return true }
        guard let userId = wire.user, !userId.isEmpty else { return false }
        if let known = users.externalVerdict(for: userId) { return known }
        guard let info: SlackUserInfoWire = try? await call("users.info", query: ["user": userId]) else { return false }
        let isOtherTeam = ownTeamId.flatMap { own in info.user.teamId.map { $0 != own } } ?? false
        let verdict = info.user.isStranger == true || isOtherTeam
        users.storeExternalVerdict(verdict, for: userId)
        return verdict
    }
}
