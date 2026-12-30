extension TasksStore {
    public func commandLineResponse() async -> HelperResponse {
        await waitForRefresh()
        if lastRefresh == nil {
            await refresh()
            await waitForRefresh()
        }
        return HelperFormatter.taskResponse(orderedItems, status: listStatus)
    }
}
