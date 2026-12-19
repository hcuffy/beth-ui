import Foundation

public struct FocusReplyContext: Sendable {
    public var timer: FocusTimerState
    public var ownerName: String?
    public var timeZone: TimeZone
    public var includesTaskName: Bool

    public init(timer: FocusTimerState, ownerName: String? = nil, timeZone: TimeZone = .current, includesTaskName: Bool = true) {
        self.timer = timer
        self.ownerName = ownerName
        self.timeZone = timeZone
        self.includesTaskName = includesTaskName
    }
}

public enum FocusReplyTemplate {
    public static let taskNameLimit = 80
    private static let closing = " I will notify him. My name is Beth, by the way."

    public static func text(for context: FocusReplyContext) -> String {
        let owner = context.ownerName.map(ControlCharacterSanitizer.singleLine).flatMap { $0.isEmpty ? nil : escaped($0) }
        let subject = owner.map { "\($0)'s" } ?? "he's"
        return "Hey, \(subject) currently focused right now.\(activity(context))\(closing)"
    }

    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func timeText(_ date: Date, in timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func activity(_ context: FocusReplyContext) -> String {
        guard context.includesTaskName, case .running(let rawName, let startTime) = context.timer else { return "" }
        let name = String(ControlCharacterSanitizer.singleLine(rawName).prefix(taskNameLimit)).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return "" }
        let since = startTime.map { " since \(timeText($0, in: context.timeZone))" } ?? ""
        return " Working on \(escaped(name))\(since),"
    }
}
