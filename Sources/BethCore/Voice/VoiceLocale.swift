import Foundation

public enum VoiceLocale {
    public static func normalized(_ identifier: String) -> String {
        identifier.replacingOccurrences(of: "_", with: "-").lowercased()
    }

    public static func isInstalled(_ identifier: String, in installed: [String]) -> Bool {
        let wanted = normalized(identifier)
        return installed.contains { normalized($0) == wanted }
    }
}
