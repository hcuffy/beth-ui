import Foundation

public enum LocalTaskOrigin: String, Codable, Equatable, Sendable {
    case grokBot

    public var title: String {
        switch self {
        case .grokBot: "Grok Bot"
        }
    }
}

public struct LocalTask: Identifiable, Equatable, Codable, Sendable {
    public var id: String
    public var title: String
    public var note: String?
    public var createdAt: Date
    public var origin: LocalTaskOrigin

    public init(id: String = UUID().uuidString, title: String, note: String?, createdAt: Date, origin: LocalTaskOrigin) {
        self.id = id
        self.title = title
        self.note = note
        self.createdAt = createdAt
        self.origin = origin
    }
}

public struct LocalTaskDraft: Equatable, Sendable {
    public var title: String
    public var note: String?
    public var origin: LocalTaskOrigin

    public init(title: String, note: String? = nil, origin: LocalTaskOrigin) {
        self.title = title
        self.note = note
        self.origin = origin
    }
}
