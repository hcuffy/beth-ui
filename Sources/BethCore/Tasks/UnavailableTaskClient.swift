struct UnavailableTaskClient: TaskClient {
    let source: TaskSource
    let error: TaskClientError

    func currentAccount() async throws(TaskClientError) -> TaskAccount { throw error }

    func assignedItems() async throws(TaskClientError) -> [WorkItem] { throw error }

    func fetchAssigned() async throws(TaskClientError) -> TaskFetchResult { throw error }
}
