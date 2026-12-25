import Foundation

public struct LocalTaskOrigin: Equatable, Sendable {
    public static let clientNameLimit = 40
    public static let genericTitle = "Remote connector"
    public static let voiceTitle = "Voice"
    public static let remoteConnector = LocalTaskOrigin(clientName: nil)
    public static let voice = LocalTaskOrigin(kind: .voice)

    enum Kind: String {
        case remoteConnector
        case voice
    }

    public let clientName: String?
    let kind: Kind

    private init(kind: Kind) {
        self.kind = kind
        clientName = nil
    }

    public init(clientName: String?) {
        kind = .remoteConnector
        self.clientName = clientName.flatMap(Self.cleanedClientName)
    }

    public var title: String {
        if kind == .voice { return Self.voiceTitle }
        guard let clientName else { return Self.genericTitle }
        return "\(Self.genericTitle) (\(clientName))"
    }

    public static func cleanedClientName(_ text: String) -> String? {
        let cleaned = String(ControlCharacterSanitizer.singleLine(text).prefix(clientNameLimit))
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? nil : cleaned
    }
}

extension LocalTaskOrigin: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case clientName
    }

    public init(from decoder: any Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: CodingKeys.self) {
            if try keyed.decodeIfPresent(String.self, forKey: .kind) == Kind.voice.rawValue {
                self = .voice
                return
            }
            self.init(clientName: try keyed.decodeIfPresent(String.self, forKey: .clientName))
            return
        }
        self.init(clientName: nil)
    }

    public func encode(to encoder: any Encoder) throws {
        var keyed = encoder.container(keyedBy: CodingKeys.self)
        try keyed.encode(kind.rawValue, forKey: .kind)
        try keyed.encodeIfPresent(clientName, forKey: .clientName)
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
