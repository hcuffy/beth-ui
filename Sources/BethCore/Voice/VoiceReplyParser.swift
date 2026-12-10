import Foundation

public struct VoiceReplyTarget: Equatable, Sendable {
    public let id: String
    public let names: [String]

    public init(id: String, names: [String]) {
        self.id = id
        self.names = names
    }
}

public enum VoiceReplyDecision: Equatable, Sendable {
    case notAReply
    case reply(targetId: String, message: String)
    case unknownAgent(String)
    case ambiguous([String])
    case emptyMessage
    case messageTooLong
}

public enum VoiceReplyParser {
    public static let messageLimit = 2_000

    private static let triggers: [[String]] = [
        ["reply", "to"], ["antworte", "an"], ["reply"], ["tell"], ["answer"], ["antworte"], ["sag"], ["sage"],
    ]
    private static let leadingLinks: Set<String> = ["to", "that", "dass", "zu"]
    private static let separators: Set<Character> = [":", ","]
    private static let fillers: Set<String> = ["the", "agent", "please", "dem", "den", "der"]

    private struct Trigger {
        let isExplicit: Bool
        let rest: String
    }

    public static func decide(_ transcript: String, targets: [VoiceReplyTarget]) -> VoiceReplyDecision {
        let cleaned = ControlCharacterSanitizer.singleLine(transcript).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trigger = split(cleaned) else { return .notAReply }
        let decision = decide(rest: trigger.rest, targets: targets)
        if case .unknownAgent = decision, !trigger.isExplicit { return .notAReply }
        return decision
    }

    private static func decide(rest: String, targets: [VoiceReplyTarget]) -> VoiceReplyDecision {
        if let index = rest.firstIndex(where: { separators.contains($0) }) {
            let phrase = words(String(rest[..<index]))
            let found = candidates(for: phrase, in: targets)
            if !found.isEmpty {
                return outcome(found, spoken: phrase.joined(separator: " "), message: String(rest[rest.index(after: index)...]))
            }
            let byPrefix = matchByPrefix(rest, targets: targets)
            if case .unknownAgent = byPrefix { return .unknownAgent(phrase.joined(separator: " ")) }
            return byPrefix
        }
        return matchByPrefix(rest, targets: targets)
    }

    private static func split(_ text: String) -> Trigger? {
        let tokens = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        let folded = tokens.map { PaletteMatcher.normalized($0).lowercased().filter { $0.isLetter || $0.isNumber } }
        guard let trigger = triggers.first(where: { folded.starts(with: $0) && folded.count > $0.count }) else { return nil }
        let rest = tokens.dropFirst(trigger.count).joined(separator: " ")
        return Trigger(isExplicit: trigger.count > 1, rest: rest)
    }

    private static func words(_ text: String) -> [String] {
        let folded = PaletteMatcher.normalized(text).lowercased()
        let spaced = String(folded.map { $0.isLetter || $0.isNumber ? $0 : " " })
        return spaced.split(whereSeparator: \.isWhitespace).map(String.init).filter { !fillers.contains($0) }
    }

    private static func candidates(for phrase: [String], in targets: [VoiceReplyTarget]) -> [VoiceReplyTarget] {
        guard !phrase.isEmpty else { return [] }
        return targets.filter { target in target.names.contains { words($0).starts(with: phrase) } }
    }

    private static func matchByPrefix(_ rest: String, targets: [VoiceReplyTarget]) -> VoiceReplyDecision {
        let tokens = rest.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        let spokenWords = tokens.map { words($0) }
        for count in stride(from: tokens.count, through: 1, by: -1) where !spokenWords[count - 1].isEmpty {
            let phrase = spokenWords.prefix(count).flatMap { $0 }
            let found = candidates(for: phrase, in: targets)
            if !found.isEmpty {
                return outcome(found, spoken: phrase.joined(separator: " "), message: withoutLeadingLink(tokens.dropFirst(count)))
            }
        }
        return .unknownAgent(spokenWords.flatMap { $0 }.prefix(3).joined(separator: " "))
    }

    private static func withoutLeadingLink(_ tokens: ArraySlice<String>) -> String {
        let remaining = tokens.count > 1 && leadingLinks.contains(tokens.first?.lowercased() ?? "") ? tokens.dropFirst() : tokens
        return remaining.joined(separator: " ")
    }

    private static func outcome(_ found: [VoiceReplyTarget], spoken: String, message: String) -> VoiceReplyDecision {
        guard let first = found.first else { return .unknownAgent(spoken) }
        guard found.count == 1 else { return .ambiguous(found.compactMap { $0.names.first }) }
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .emptyMessage }
        guard text.count <= messageLimit else { return .messageTooLong }
        return .reply(targetId: first.id, message: text)
    }
}
