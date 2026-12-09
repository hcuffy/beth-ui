import Foundation

public struct LocalTaskOrigin: Equatable, Sendable {
    public static let clientNameLimit = 40
    public static let genericTitle = "Remote connector"
    public static let remoteConnector = LocalTaskOrigin(clientName: nil)

    public let clientName: String?

    public init(clientName: String?) {
        self.clientName = clientName.flatMap(Self.cleanedClientName)
    }

    public var title: String {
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
            self.init(clientName: try keyed.decodeIfPresent(String.self, forKey: .clientName))
            return
        }
        self.init(clientName: nil)
    }

    public func encode(to encoder: any Encoder) throws {
        var keyed = encoder.container(keyedBy: CodingKeys.self)
        try keyed.encode("remoteConnector", forKey: .kind)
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
