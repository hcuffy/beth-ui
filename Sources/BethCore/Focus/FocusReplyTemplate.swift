import Foundation

public struct FocusReplyContext: Sendable {
    public var timer: FocusTimerState
    public var ownerName: String?
    public var timeZone: TimeZone
    public var locale = Locale.current
    public var pronoun = FocusReplyPronoun.them
    public var customTemplate: String?
    public var includesTaskName = false

    public init(timer: FocusTimerState, ownerName: String? = nil, timeZone: TimeZone = .current) {
        self.timer = timer
        self.ownerName = ownerName
        self.timeZone = timeZone
    }
}

public enum FocusReplyTemplate {
    public static let taskNameLimit = 80
    public static let maximumLength = 500
    public static let defaultTemplate = "Hey, {subject} focused right now.{activity} I will notify {object}. My name is Beth, by the way."
    public static let placeholders = ["{subject}", "{object}", "{activity}"]

    public static func text(for context: FocusReplyContext) -> String {
        let owner = context.ownerName.map(ControlCharacterSanitizer.singleLine).flatMap { $0.isEmpty ? nil : escaped($0) }
        let values = [
            "{subject}": owner.map { "\($0) is" } ?? context.pronoun.subject,
            "{object}": context.pronoun.object,
            "{activity}": activity(context),
        ]
        return fill(escaped(templateText(context.customTemplate)), with: values)
    }

    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func timeText(_ date: Date, in timeZone: TimeZone, locale: Locale) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone))
    }

    private static func templateText(_ custom: String?) -> String {
        guard let custom else { return defaultTemplate }
        let cleaned = ControlCharacterSanitizer.singleLine(custom).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? defaultTemplate : String(cleaned.prefix(maximumLength))
    }

    private static func fill(_ template: String, with values: [String: String]) -> String {
        var output = ""
        var remaining = Substring(template)
        while let open = remaining.firstIndex(of: "{") {
            output += remaining[..<open]
            let tail = remaining[open...]
            if let match = values.first(where: { tail.hasPrefix($0.key) }) {
                output += match.value
                remaining = tail.dropFirst(match.key.count)
            } else {
                output += "{"
                remaining = tail.dropFirst()
            }
        }
        return output + remaining
    }

    private static func activity(_ context: FocusReplyContext) -> String {
        guard context.includesTaskName, case .running(let rawName, let startTime) = context.timer else { return "" }
        let name = String(ControlCharacterSanitizer.singleLine(rawName).prefix(taskNameLimit)).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return "" }
        let since = startTime.map { " since \(timeText($0, in: context.timeZone, locale: context.locale))" } ?? ""
        return " Working on \(escaped(name))\(since)."
    }
}
