import Foundation

enum ConnectorText {
    static let titleLimit = 100

    static func clean(_ text: String, limit: Int = titleLimit) -> String {
        String(ControlCharacterSanitizer.singleLine(text).prefix(limit))
    }
}
