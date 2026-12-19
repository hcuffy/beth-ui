import Foundation

public enum TranscriptMessageRole: String, Sendable, Equatable {
    case user
    case assistant
}

public struct TranscriptMessage: Sendable, Equatable {
    public let role: TranscriptMessageRole
    public let text: String

    public init(role: TranscriptMessageRole, text: String) {
        self.role = role
        self.text = text
    }
}

public struct SearchSnippet: Sendable, Equatable {
    public let text: String
    public let highlights: [Range<String.Index>]

    public init(text: String, highlights: [Range<String.Index>]) {
        self.text = text
        self.highlights = highlights
    }
}

public enum SessionMatchLocation: Sendable, Equatable {
    case title
    case conversation(messageIndex: Int, role: TranscriptMessageRole)
}

public struct SessionSearchHit: Sendable, Equatable, Identifiable {
    public let sessionId: String
    public let location: SessionMatchLocation
    public let snippet: SearchSnippet?

    public var id: String { sessionId }

    public init(sessionId: String, location: SessionMatchLocation, snippet: SearchSnippet?) {
        self.sessionId = sessionId
        self.location = location
        self.snippet = snippet
    }
}

public struct SessionSearchResults: Sendable, Equatable {
    public let query: String
    public let words: [String]
    public let hits: [SessionSearchHit]

    public init(query: String, words: [String], hits: [SessionSearchHit]) {
        self.query = query
        self.words = words
        self.hits = hits
    }

    public func hit(sessionId: String) -> SessionSearchHit? {
        hits.first { $0.sessionId == sessionId }
    }
}

public protocol SessionContentSearching: Sendable {
    func search(query: String, in snapshots: [SessionSnapshot]) async -> SessionSearchResults
    func clear() async
}

struct IndexedMessage: Sendable, Equatable {
    let role: TranscriptMessageRole
    let text: String
    let folded: String
}
