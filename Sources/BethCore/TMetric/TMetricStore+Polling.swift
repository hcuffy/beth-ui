extension TMetricStore {
    public func viewerAppeared() {
        viewerCount += 1
        guard viewerCount == 1 else { return }
        poller.startNow()
    }

    public func viewerDisappeared() {
        viewerCount = max(0, viewerCount - 1)
        guard viewerCount == 0, !pollsInBackground else { return }
        poller.stop()
    }

    public func startBackgroundPolling() {
        guard !pollsInBackground else { return }
        pollsInBackground = true
        guard !poller.isRunning else { return }
        poller.startNow()
    }

    public func handleWake() {
        poller.wake()
    }

    public func stopBackgroundPolling() {
        pollsInBackground = false
        guard viewerCount == 0 else { return }
        poller.stop()
    }
}
