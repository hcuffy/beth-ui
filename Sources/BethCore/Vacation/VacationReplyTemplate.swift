import Foundation

public struct VacationReplyContext: Sendable {
    public var message: String?
    public var returnDay: VacationReturnDay?
    public var timeZone: TimeZone
    public var locale: Locale

    public init(message: String? = nil, returnDay: VacationReturnDay? = nil, timeZone: TimeZone = .autoupdatingCurrent, locale: Locale = .current) {
        self.message = message
        self.returnDay = returnDay
        self.timeZone = timeZone
        self.locale = locale
    }
}

public enum VacationReplyTemplate {
    public static let maximumLength = 500
    public static let defaultMessage = "I'm currently on vacation and away from Slack."
    private static let sentenceEndings: Set<Character> = [".", "!", "?", "…"]

    public static func text(for context: VacationReplyContext) -> String {
        let body = FocusReplyTemplate.escaped(messageText(context.message))
        guard let returnDay = context.returnDay else { return body }
        let separator = body.last.map { sentenceEndings.contains($0) } == true ? " " : ". "
        return body + separator + "I'll be back on \(dateText(returnDay, context: context))."
    }

    static func dateText(_ returnDay: VacationReturnDay, context: VacationReplyContext) -> String {
        let date = returnDay.startOfDay(in: VacationSchedule.calendar(in: context.timeZone))
        return date.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: context.locale, timeZone: context.timeZone))
    }

    private static func messageText(_ custom: String?) -> String {
        guard let custom else { return defaultMessage }
        let cleaned = ControlCharacterSanitizer.singleLine(custom).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? defaultMessage : String(cleaned.prefix(maximumLength))
    }
}
