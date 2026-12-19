import Foundation
import Observation

@MainActor
@Observable
public final class SessionSearchModel {
    public static let debounce: Duration = .milliseconds(200)

    public private(set) var results: SessionSearchResults?
    public private(set) var isSearching = false

    @ObservationIgnored private let searcher: any SessionContentSearching
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var generation = 0

    public init(searcher: any SessionContentSearching, pause: Duration = SessionSearchModel.debounce) {
        self.searcher = searcher
        self.pause = pause
    }

    public func titleHits(query: String, in snapshots: [SessionSnapshot]) -> SessionSearchResults {
        let words = SearchText.words(in: query)
        guard !words.isEmpty else { return SessionSearchResults(query: query, words: [], hits: []) }
        return SessionSearchResults(query: query, words: words, hits: snapshots.compactMap { SessionSearchMatcher.titleHit(for: $0, words: words) })
    }

    public func run(query: String, in snapshots: [SessionSnapshot]) async {
        generation += 1
        let mine = generation
        guard !SearchText.words(in: query).isEmpty else {
            results = nil
            isSearching = false
            await searcher.clear()
            return
        }
        isSearching = true
        defer { if mine == generation { isSearching = false } }
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled, mine == generation else { return }
        let found = await searcher.search(query: query, in: snapshots)
        guard !Task.isCancelled, mine == generation else { return }
        results = found
    }
}
