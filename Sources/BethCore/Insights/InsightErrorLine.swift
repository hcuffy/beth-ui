import Foundation

enum InsightErrorLine {
    static let maximumLength = 200

    static func first(in text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = lines.first(where: { !$0.isEmpty && !$0.hasPrefix("Exit code") }) else { return nil }
        let numberless = InsightRedactor.redactKey(first).replacing(/[0-9]+/, with: "N")
        return String(numberless.prefix(maximumLength))
    }
}

enum InsightSessionDates {
    static func parse(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        return try? Date(text, strategy: Date.ISO8601FormatStyle())
    }
}
