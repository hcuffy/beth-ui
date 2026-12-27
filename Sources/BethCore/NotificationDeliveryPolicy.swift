public struct NotificationDeliveryState: Equatable, Sendable {
    public var isQuiet: Bool
    public var isSilenced: Bool

    public init(isQuiet: Bool, isSilenced: Bool) {
        self.isQuiet = isQuiet
        self.isSilenced = isSilenced
    }
}

public enum NotificationDeliveryPolicy {
    public static let approvalCategory = "connector.approval"

    public static func delivers(category: String, state: NotificationDeliveryState) -> Bool {
        category == approvalCategory || !(state.isQuiet || state.isSilenced)
    }
}
