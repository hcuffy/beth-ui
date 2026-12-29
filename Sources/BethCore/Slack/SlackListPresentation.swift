public struct SlackListPresentation: Equatable, Sendable {
    public var showsStatus: Bool
    public var showsHeadline: Bool
    public var showsEmptyState: Bool

    public init(state: SlackState, isFaultShown: Bool, hasItems: Bool) {
        var isFailed = false
        if case .failed = state { isFailed = true }
        let isBroken = isFailed || isFaultShown
        showsStatus = !(isFailed && isFaultShown)
        showsHeadline = hasItems || !isBroken
        showsEmptyState = !hasItems && !isBroken
    }
}
