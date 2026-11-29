import Foundation

struct SlackChannelState: Equatable {
    var listed: SlackChannelWire
    var unreadCount: Int
    var lastRead: String
}

enum SlackUnreadSelector {
    static func mostRecent(_ channels: [SlackChannelWire], limit: Int) -> [SlackChannelWire] {
        let sorted = channels.sorted { left, right in
            let leftUpdated = left.updated ?? 0
            let rightUpdated = right.updated ?? 0
            return leftUpdated == rightUpdated ? left.id < right.id : leftUpdated > rightUpdated
        }
        return Array(sorted.prefix(limit))
    }

    static func unread(_ states: [SlackChannelState]) -> [SlackChannelState] {
        states.filter { $0.unreadCount > 0 }
    }

    static func seconds(fromUpdated updated: Double?) -> Double {
        guard let updated, updated > 0 else { return 0 }
        return updated > 100_000_000_000 ? updated / 1000 : updated
    }
}
