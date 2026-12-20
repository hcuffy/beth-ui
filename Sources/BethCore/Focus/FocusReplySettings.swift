import Foundation
import Observation

public enum FocusReplyPronoun: String, CaseIterable, Identifiable, Sendable {
    case they
    case he
    case she

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .they: "They / them"
        case .he: "He / him"
        case .she: "She / her"
        }
    }

    var subject: String {
        switch self {
        case .they: "they're"
        case .he: "he's"
        case .she: "she's"
        }
    }

    var object: String {
        switch self {
        case .they: "them"
        case .he: "him"
        case .she: "her"
        }
    }
}

@MainActor
@Observable
public final class FocusReplySettings {
    private static let pronounKey = "focusReplyPronoun"
    private static let templateKey = "focusReplyTemplate"

    @ObservationIgnored private let userDefaults: UserDefaults

    public var pronoun: FocusReplyPronoun {
        didSet { userDefaults.set(pronoun.rawValue, forKey: Self.pronounKey) }
    }

    public var template: String {
        didSet {
            if template.count > FocusReplyTemplate.maximumLength { template = String(template.prefix(FocusReplyTemplate.maximumLength)) }
            userDefaults.set(template, forKey: Self.templateKey)
        }
    }

    public init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        pronoun = userDefaults.string(forKey: Self.pronounKey).flatMap(FocusReplyPronoun.init(rawValue:)) ?? .they
        template = String((userDefaults.string(forKey: Self.templateKey) ?? "").prefix(FocusReplyTemplate.maximumLength))
    }

    public var customTemplate: String? {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public func resetTemplate() {
        template = ""
    }
}
