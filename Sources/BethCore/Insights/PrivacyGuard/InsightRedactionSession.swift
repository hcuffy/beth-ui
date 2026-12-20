import Foundation

public final class InsightRedactionSession {
    static let maximumReservedNumber = 1_000_000

    private var numbers: [PIIEntityKind: [String: Int]] = [:]
    private var highestNumbers: [PIIEntityKind: Int] = [:]

    public init() {}

    func placeholder(for kind: PIIEntityKind, value: String) -> String {
        if let existing = numbers[kind]?[value] {
            return format(kind, existing)
        }
        let next = (highestNumbers[kind] ?? 0) + 1
        highestNumbers[kind] = next
        numbers[kind, default: [:]][value] = next
        return format(kind, next)
    }

    func reserveNumbers(in text: String) {
        for match in text.matches(of: /<([A-Z_]+)_(\d+)>/) {
            guard let kind = PIIEntityKind(rawValue: String(match.output.1)), let number = Int(match.output.2),
                number <= Self.maximumReservedNumber
            else { continue }
            highestNumbers[kind] = max(highestNumbers[kind] ?? 0, number)
        }
    }

    private func format(_ kind: PIIEntityKind, _ number: Int) -> String {
        "<\(kind.rawValue)_\(number)>"
    }
}
