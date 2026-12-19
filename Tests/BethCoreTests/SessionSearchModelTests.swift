import BethCore
import Foundation
import Synchronization
import Testing

@testable import BethCore

private actor Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func open() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}

private final class RecordingSearcher: SessionContentSearching {
    private let queries = Mutex<[String]>([])
    private let clears = Mutex(0)
    private let gates: [String: Gate]

    init(gates: [String: Gate] = [:]) {
        self.gates = gates
    }

    var searchedQueries: [String] { queries.withLock { $0 } }

    var clearCount: Int { clears.withLock { $0 } }

    func clear() async {
        clears.withLock { $0 += 1 }
    }

    func search(query: String, in snapshots: [SessionSnapshot]) async -> SessionSearchResults {
        queries.withLock { $0.append(query) }
        await gates[query]?.wait()
        return SessionSearchResults(
            query: query, words: [query], hits: [SessionSearchHit(sessionId: query, location: .title, snippet: nil)])
    }
}

@MainActor
struct SessionSearchModelTests {
    @Test func publishesResultsForTheQuery() async {
        let model = SessionSearchModel(searcher: RecordingSearcher(), pause: .zero)
        await model.run(query: "zebra", in: [])
        #expect(model.results?.query == "zebra")
        #expect(!model.isSearching)
    }

    @Test func emptyQueryClearsResultsWithoutSearching() async {
        let searcher = RecordingSearcher()
        let model = SessionSearchModel(searcher: searcher, pause: .zero)
        await model.run(query: "zebra", in: [])
        await model.run(query: "  ", in: [])
        #expect(model.results == nil)
        #expect(searcher.searchedQueries == ["zebra"])
        #expect(searcher.clearCount == 1)
    }

    @Test func slowOlderSearchNeverOverwritesNewerResults() async {
        let gate = Gate()
        let model = SessionSearchModel(searcher: RecordingSearcher(gates: ["old": gate]), pause: .zero)
        let older = Task { await model.run(query: "old", in: []) }
        while model.isSearching == false { await Task.yield() }
        await model.run(query: "new", in: [])
        #expect(model.results?.query == "new")
        await gate.open()
        await older.value
        #expect(model.results?.query == "new")
        #expect(!model.isSearching)
    }

    @Test func cancelledTypingBurstSearchesOnlyTheLastQuery() async {
        let searcher = RecordingSearcher()
        let model = SessionSearchModel(searcher: searcher, pause: .milliseconds(100))
        let first = Task { await model.run(query: "z", in: []) }
        try? await Task.sleep(for: .milliseconds(10))
        first.cancel()
        let second = Task { await model.run(query: "ze", in: []) }
        try? await Task.sleep(for: .milliseconds(10))
        second.cancel()
        await model.run(query: "zeb", in: [])
        await first.value
        await second.value
        #expect(searcher.searchedQueries == ["zeb"])
        #expect(model.results?.query == "zeb")
    }

    @Test func cancelledSearchLeavesNoSpinner() async {
        let model = SessionSearchModel(searcher: RecordingSearcher(), pause: .milliseconds(100))
        let task = Task { await model.run(query: "zebra", in: []) }
        try? await Task.sleep(for: .milliseconds(10))
        task.cancel()
        await task.value
        #expect(!model.isSearching)
        #expect(model.results == nil)
    }

    @Test func titleHitsAnswerImmediatelyFromMetadata() {
        let model = SessionSearchModel(searcher: RecordingSearcher(), pause: .zero)
        let snapshot = SessionSearchFixtures.snapshot(lines: SessionSearchFixtures.conversation, directory: SessionFixtures.makeTemporaryDirectory())
        #expect(model.titleHits(query: "BUILD", in: [snapshot]).hits.map(\.location) == [.title])
        #expect(model.titleHits(query: "zebra", in: [snapshot]).hits.isEmpty)
    }
}
