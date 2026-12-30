extension TasksStore {
    public func refreshAfterCredentialChange() async {
        await waitForRefresh()
        await refresh()
    }

    func waitForRefresh() async {
        while isRefreshing {
            await withCheckedContinuation { refreshWaiters.append($0) }
        }
    }

    func resumeRefreshWaiters() {
        let waiters = refreshWaiters
        refreshWaiters = []
        for waiter in waiters { waiter.resume() }
    }
}
