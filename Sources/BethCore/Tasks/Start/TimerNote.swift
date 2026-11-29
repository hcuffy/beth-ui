import Foundation

public enum TimerNote {
    public static let characterLimit = 200

    public static func make(for item: WorkItem) -> String {
        let head = ControlCharacterSanitizer.singleLine("\(item.identifier) \(item.title)")
        let link = " (\(item.url.absoluteString))"
        guard link.count < characterLimit else { return String(head.prefix(characterLimit)) }
        let room = characterLimit - link.count
        return head.count <= room ? head + link : String(head.prefix(room)) + link
    }

    public static func limited(_ text: String) -> String {
        String(ControlCharacterSanitizer.singleLine(text).prefix(characterLimit))
    }
}
