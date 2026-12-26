import Foundation

extension FocusStore {
    static let maximumDismissedChannels = 200

    public func dismiss(_ entry: FocusPendingEntry) {
        guard pendingEntries.contains(where: { $0.id == entry.id }) else { return }
        pendingEntries.removeAll { $0.id == entry.id }
        dismissedThrough[entry.channelId] = entry.incomingMessageTs
        if isEnabled, let focusStartedAt, entry.createdAt >= focusStartedAt { handledChannelIds.insert(entry.channelId) }
        trimDismissed()
        if pendingEntries.isEmpty { isReminderActive = false }
        persist()
        reconcile()
    }

    private func trimDismissed() {
        guard dismissedThrough.count > Self.maximumDismissedChannels else { return }
        let ordered = dismissedThrough.sorted { SlackTimestamp.value($0.value) < SlackTimestamp.value($1.value) }
        for (channelId, _) in ordered.prefix(dismissedThrough.count - Self.maximumDismissedChannels) {
            dismissedThrough[channelId] = nil
        }
    }
}
