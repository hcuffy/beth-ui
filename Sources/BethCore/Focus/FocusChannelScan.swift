import Foundation

struct FocusChannelScan: Equatable {
    static let rescanInterval: TimeInterval = 600

    var updated: Double
    var lastMessageValue: Double
    var scannedAt: Date

    func isFresh(for channel: SlackDirectChannel, now: Date) -> Bool {
        channel.updated > 0 && channel.updated <= updated && now.timeIntervalSince(scannedAt) < Self.rescanInterval
    }
}

struct FocusChannelFetch {
    var channel: SlackDirectChannel
    var since: String
}

struct FocusScanWindow {
    var startedAt: Date
    var now: Date
}

enum FocusChannelPlanner {
    static func due(_ channels: [SlackDirectChannel], scans: [String: FocusChannelScan], window: FocusScanWindow) -> [FocusChannelFetch] {
        let startedValue = window.startedAt.timeIntervalSince1970
        return channels.compactMap { channel in
            let scan = scans[channel.id]
            if let scan, scan.isFresh(for: channel, now: window.now) { return nil }
            let floor = max(startedValue, scan?.lastMessageValue ?? 0)
            return FocusChannelFetch(channel: channel, since: String(format: "%.6f", floor))
        }
    }
}

extension FocusStore {
    static let maximumPendingEntries = 50
    nonisolated static let sendScope = "chat:write"

    var isRateLimited: Bool {
        rateLimitedUntil.map { $0 > dependencies.now() } ?? false
    }

    func channelsDueForScan(_ channels: [SlackDirectChannel], startedAt: Date) -> [FocusChannelFetch] {
        FocusChannelPlanner.due(channels, scans: channelScans, window: FocusScanWindow(startedAt: startedAt, now: dependencies.now()))
    }

    func recordScan(of channel: SlackDirectChannel, messages: [SlackDirectMessage]) {
        let newest = messages.map { SlackTimestamp.value($0.ts) }.max() ?? 0
        let previous = channelScans[channel.id]?.lastMessageValue ?? 0
        channelScans[channel.id] = FocusChannelScan(
            updated: channel.updated, lastMessageValue: max(previous, newest), scannedAt: dependencies.now())
    }

    func raiseRateLimitProblem() {
        guard let until = rateLimitedUntil else { return }
        let remaining = max(1, Int(until.timeIntervalSince(dependencies.now()).rounded(.up)))
        raise(.message(SlackError.rateLimited(retryAfterSeconds: remaining).message))
    }
}
