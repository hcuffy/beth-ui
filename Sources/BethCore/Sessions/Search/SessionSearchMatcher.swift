import Foundation

enum SessionSearchMatcher {
    static func titleHit(for snapshot: SessionSnapshot, words: [String]) -> SessionSearchHit? {
        missingWords(of: snapshot, words: words).isEmpty ? SessionSearchHit(sessionId: snapshot.id, location: .title, snippet: nil) : nil
    }

    static func hit(for snapshot: SessionSnapshot, messages: [IndexedMessage], words: [String]) -> SessionSearchHit? {
        let missing = missingWords(of: snapshot, words: words)
        guard !missing.isEmpty else { return SessionSearchHit(sessionId: snapshot.id, location: .title, snippet: nil) }
        var covered = Set<String>()
        var best: (index: Int, count: Int)?
        for (index, message) in messages.enumerated() {
            let present = missing.filter { SearchText.contains(message.folded, word: $0) }
            guard !present.isEmpty else { continue }
            covered.formUnion(present)
            if best == nil || present.count > best?.count ?? 0 { best = (index, present.count) }
            if present.count == missing.count { break }
        }
        guard covered.count == missing.count, let best else { return nil }
        let message = messages[best.index]
        return SessionSearchHit(
            sessionId: snapshot.id,
            location: .conversation(messageIndex: best.index, role: message.role),
            snippet: SnippetBuilder.snippet(in: message.text, words: words)
        )
    }

    private static func missingWords(of snapshot: SessionSnapshot, words: [String]) -> [String] {
        let fields = [snapshot.title, snapshot.projectName, snapshot.branch, snapshot.configLabel].joined(separator: " ")
        let haystack = SearchText.fold(fields)
        return words.filter { !SearchText.contains(haystack, word: $0) }
    }
}
