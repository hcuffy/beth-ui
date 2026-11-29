import Foundation

public enum MenuBarBadge {
    public static let maximumShown = 99

    public static func text(count: Int) -> String? {
        guard count > 0 else { return nil }
        return count > maximumShown ? "\(maximumShown)+" : String(count)
    }

    public static func accessibilityLabel(count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1 ? "1 item needs you" : "\(count) items need you"
    }
}
