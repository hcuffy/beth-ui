import Foundation

extension TMetricStore {
    public var voiceTimerState: VoiceTimerState {
        guard hasLoadedTimer else { return .unknown }
        return timer.map(VoiceTimerState.running) ?? .stopped
    }

    public func readTimerFresh() async -> Bool {
        if supervisor.health(of: .tmetric).isFaulted { await supervisor.resume(.tmetric) }
        var didRead = false
        await supervisor.perform(.tmetric) {
            await self.waitForRefresh()
            didRead = try await self.refreshTimerOnce()
        }
        return didRead
    }

    func finishRefresh() {
        isRefreshingTimer = false
        let waiters = refreshWaiters
        refreshWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    private func waitForRefresh() async {
        while isRefreshingTimer {
            await withCheckedContinuation { refreshWaiters.append($0) }
        }
    }
}
