import Foundation
import Observation

public enum FocusReplyPronoun: String, CaseIterable, Identifiable, Sendable {
    case him
    case her

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .him: "He / him"
        case .her: "She / her"
        }
    }

    init(storedValue: String?) {
        switch storedValue {
        case "her", "she": self = .her
        default: self = .him
        }
    }

    var subject: String {
        switch self {
        case .him: "he's"
        case .her: "she's"
        }
    }

    var object: String { rawValue }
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
        pronoun = FocusReplyPronoun(storedValue: userDefaults.string(forKey: Self.pronounKey))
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
