extension TasksStore {
    public func load() {
        guard !isLoaded else { return }
        isLoaded = true
        seenIds = seenStorage?.load(now: dependencies.now()) ?? [:]
    }
}
