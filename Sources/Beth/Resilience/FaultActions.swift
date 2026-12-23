struct FaultActions {
    var retry: @MainActor () async -> Void
    var openSettings: @MainActor () -> Void
}
