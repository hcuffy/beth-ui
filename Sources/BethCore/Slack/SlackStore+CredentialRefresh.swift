extension SlackStore {
    public func refreshAfterCredentialChange() async {
        while isRefreshing {
            await withCheckedContinuation { refreshWaiters.append($0) }
        }
        await refresh()
    }

    func resumeRefreshWaiters() {
        let waiters = refreshWaiters
        refreshWaiters = []
        for waiter in waiters { waiter.resume() }
    }
}
